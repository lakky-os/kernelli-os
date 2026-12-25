; ============================================================================
;  boot.asm — kerneLiOS custom NASM bootloader (El Torito No-Emulation)
; ----------------------------------------------------------------------------
;  100% our own bootloader. No GRUB, no isolinux, no syslinux.
;
;  Memory layout:
;    0x07C00  this bootloader (loaded by BIOS)
;    0x07E00  cmdline buffer (right after us)
;    0x10000  Linux real-mode setup (= boot_params / zero_page)
;    0x20000  BIOS disk-read scratch (one CD sector = 2048 B)
;    0x100000 Linux protected-mode kernel (1 MiB)
;    0x1000000 initramfs (16 MiB)
; ===========================================================================

[BITS 16]
[ORG 0x7C00]

; --- Patched by build_iso.py after ISO layout is known ---
KERNEL_LBA      equ 230789
INITRD_LBA      equ 37
INITRD_LOAD     equ 0x04000000   ; 64 MiB — above decompressed kernel
KERNEL_SIZE     equ 10966016
INITRD_SIZE     equ 1810284

; --- Constants ---
HDRS_MAGIC      equ 0x53726448   ; "HdrS"
LOADF_HIGH      equ 0x01
LOADF_HEAP      equ 0x80
LOADF_QUIET     equ 0x20          ; suppress video mode change

; --- Entry: BIOS jumps to 0x7C00, so we must put code (or a jump) first.
    jmp start
    nop
    times 14 db 0                ; padding so DAP stays aligned

; --- DAP for INT 13h AH=42h ---
align 4
dap:
    db 0x10
    db 0
    dw 1
    dw 0x0000
    dw 0x2000                    ; buffer at 0x20000
    dq 0

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    cld                          ; ensure forward direction

    mov [boot_drive], dl

    mov si, msg_banner
    call print_str

    ; --- Enable A20 (port 0x92) ---
    in  al, 0x92
    or  al, 0x02
    and al, 0xFE
    out 0x92, al

    ; --- Enable "unreal mode" so FS can address all 4 GiB ---
    lgdt [gdt_desc]
    mov eax, cr0
    or  eax, 1
    mov cr0, eax
    mov bx, 0x10                 ; 4 GiB data segment
    mov fs, bx
    and eax, ~1
    mov cr0, eax                 ; back to real mode; FS retains 4 GiB

    ; ============================================================
    ;  STAGE 1 — Load real-mode setup to 0x10000
    ; ============================================================
    mov si, msg_setup
    call print_str

    ; Read 1 CD sector of kernel to 0x20000
    mov eax, KERNEL_LBA
    call read_one_sector
    jc disk_err

    ; setup_sects at 0x20000:0x1F1
    mov bx, 0x2000
    mov es, bx
    mov al, [es:0x01F1]
    test al, al
    jnz .have_ss
    mov al, 4
.have_ss:
    mov [setup_sects], al

    ; Verify HdrS magic at 0x20000:0x202
    mov eax, [es:0x0202]
    cmp eax, HDRS_MAGIC
    jne not_linux

    ; setup_bytes = (setup_sects+1) << 9
    xor ax, ax
    mov al, [setup_sects]
    inc ax
    shl ax, 9
    mov [setup_bytes], ax

    ; setup_cd_sects = ceil(setup_bytes / 2048)
    mov ax, [setup_bytes]
    add ax, 2047
    shr ax, 11
    mov [setup_cd_sects], ax

    ; --- Copy first 2048 bytes from 0x20000 to 0x10000 ---
    push ds
    mov ax, 0x2000
    mov ds, ax
    xor si, si
    mov ax, 0x1000
    mov es, ax
    xor di, di
    mov cx, 1024                 ; 2048 bytes = 1024 words
    rep movsw
    pop ds

    ; --- Read remaining setup CD sectors to 0x10000+2048*n ---
    mov cx, [setup_cd_sects]
    cmp cx, 1
    jbe .setup_done
    dec cx
    mov [setup_remaining], cx
    mov dword [cur_lba], KERNEL_LBA
    inc dword [cur_lba]
    mov word [cur_dest_off], 2048

.next_setup_sec:
    mov eax, [cur_lba]
    call read_one_sector
    jc disk_err

    ; read cur_dest_off BEFORE switching DS to 0x2000
    mov di, [cur_dest_off]
    push ds
    mov ax, 0x2000
    mov ds, ax
    xor si, si
    mov ax, 0x1000
    mov es, ax
    ; di already set above
    mov cx, 1024
    rep movsw
    pop ds

    add word [cur_dest_off], 2048
    inc dword [cur_lba]
    dec word [setup_remaining]
    jnz .next_setup_sec

.setup_done:
    mov si, msg_ok
    call print_str

    ; ============================================================
    ;  STAGE 2 — Patch boot_params at 0x10000
    ; ============================================================
    mov ax, 0x1000
    mov es, ax

    ; Copy cmdline to 0x21000 (right after setup area, safe location)
    ; This ensures the kernel decompressor can read it even if
    ; the 0x7C00 area is cleared during boot.
    push ds
    push es
    mov ax, 0x0000
    mov ds, ax              ; DS = 0 (our bootloader segment)
    mov si, cmdline         ; DS:SI = source cmdline (linear 0x7F9C)
    mov ax, 0x2100
    mov es, ax              ; ES = 0x2100
    xor di, di              ; ES:DI = 0x21000 (above heap, safe)
    mov cx, 256
    rep movsb
    pop es
    pop ds

    ; loadflags (0x210): LOADF_HIGH(0x01) | LOADF_HEAP(0x80)
    mov byte [es:0x210], 0x81
    ; heap_end_ptr (0x224) = 0xFE00
    mov word [es:0x224], 0xFE00
    ; ramdisk_image (0x218)
    mov dword [es:0x218], INITRD_LOAD
    ; ramdisk_size (0x21C)
    mov dword [es:0x21C], INITRD_SIZE
    ; cmd_line_ptr (0x22C) = 0x21000 (where we copied cmdline)
    mov dword [es:0x22C], 0x21000
    ; ramdisk_max (0x230)
    mov dword [es:0x230], 0xFFFFFFFF

    ; ============================================================
    ;  STAGE 3 — Load protected-mode kernel to 0x100000
    ; ============================================================
    mov si, msg_kernel
    call print_str

    xor eax, eax
    mov ax, [setup_cd_sects]
    add eax, KERNEL_LBA
    mov [cur_lba], eax

    mov eax, KERNEL_SIZE
    xor ebx, ebx
    mov bx, [setup_bytes]
    sub eax, ebx
    mov [pm_bytes_left], eax
    mov dword [pm_dest], 0x100000

.next_kernel_sec:
    mov eax, [pm_bytes_left]
    test eax, eax
    jz .kernel_done

    mov eax, [cur_lba]
    call read_one_sector
    jc disk_err

    ; copy up to 2048 bytes from 0x20000 to FS:pm_dest
    ; IMPORTANT: we read pm_dest/pm_bytes_left BEFORE switching DS to 0x2000
    mov edi, [pm_dest]           ; EDI = pm_dest (dest offset in FS)
    mov ecx, 2048
    mov eax, [pm_bytes_left]
    cmp eax, 2048
    jae .k_full
    mov ecx, eax
.k_full:
    ; ECX = byte count to copy (<= 2048)
    push ds
    mov ax, 0x2000
    mov ds, ax                   ; DS = 0x2000 (source buffer)
    xor si, si
    ; truncate count to 16-bit CX (max 2048 fits)
    mov cx, cx
    test cx, cx
    jz .k_skip
.k_copy_byte:
    mov al, [ds:si]
    mov [fs:edi], al
    inc si
    inc edi
    dec cx
    jnz .k_copy_byte
.k_skip:
    pop ds                       ; restore DS = 0

    mov eax, [pm_bytes_left]
    sub eax, 2048
    jnc .k_upd
    xor eax, eax
.k_upd:
    mov [pm_bytes_left], eax
    add dword [pm_dest], 2048
    inc dword [cur_lba]
    jmp .next_kernel_sec

.kernel_done:
    mov si, msg_ok
    call print_str

    ; ============================================================
    ;  STAGE 4 — Load initramfs to INITRD_LOAD
    ; ============================================================
    mov si, msg_initrd
    call print_str

    mov dword [cur_lba], INITRD_LBA
    mov eax, INITRD_SIZE
    mov [pm_bytes_left], eax
    mov dword [pm_dest], INITRD_LOAD

.next_initrd_sec:
    mov eax, [pm_bytes_left]
    test eax, eax
    jz .initrd_done

    mov eax, [cur_lba]
    call read_one_sector
    jc .initrd_done

    ; read pm_dest and pm_bytes_left BEFORE switching DS to 0x2000
    mov edi, [pm_dest]
    mov ecx, 2048
    mov eax, [pm_bytes_left]
    cmp eax, 2048
    jae .i_full
    mov ecx, eax
.i_full:
    push ds
    mov ax, 0x2000
    mov ds, ax
    xor si, si
    mov cx, cx
    test cx, cx
    jz .i_skip
.i_copy_byte:
    mov al, [ds:si]
    mov [fs:edi], al
    inc si
    inc edi
    dec cx
    jnz .i_copy_byte
.i_skip:
    pop ds

    mov eax, [pm_bytes_left]
    sub eax, 2048
    jnc .i_upd
    xor eax, eax
.i_upd:
    mov [pm_bytes_left], eax
    add dword [pm_dest], 2048
    inc dword [cur_lba]
    jmp .next_initrd_sec

.initrd_done:
    mov si, msg_ok
    call print_str

    ; ============================================================
    ;  STAGE 5 — Jump to real-mode kernel entry 0x1020:0x0002
    ; ============================================================
    mov si, msg_boot
    call print_str

    cli
    ; Linux boot protocol: setup code expects to be entered with:
    ;   CS = setup_seg (0x1020), IP = 0x0000
    ;   DS = ES = SS = 0x1000 (start of real-mode kernel code = boot_params)
    ;   SP = anywhere below boot_params (e.g., 0xFF00)
    ; This matches GRUB's behavior:
    ;   segment = real_mode_base >> 4  (= 0x1000)
    ;   gs = fs = es = ds = ss = segment  (= 0x1000)
    ;   cs = segment + 0x20  (= 0x1020)
    ;   ip = 0

    ; CRITICAL: Reset FS and GS to clear unreal-mode 4 GiB base.
    ; Our bootloader set FS = 0x10 (4 GiB data segment) for unreal mode.
    ; If FS retains the 4 GiB base, the kernel's GDT load + protected mode
    ; transition can triple-fault because the CPU descriptor cache for FS
    ; still points to our (now invalid) 4 GiB segment.
    xor ax, ax
    mov fs, ax
    mov gs, ax

    ; Reload DS/ES/SS to real-mode values (clears descriptor cache)
    mov ax, 0x1000
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFF00
    xor dx, dx
    xor bp, bp
    xor di, di
    xor si, si

    ; Load a NULL GDT to clear our GDT (kernel will load its own)
    ; This prevents the kernel from inheriting our GDT by accident.
    ; Actually, keep GDT — kernel loads its own early. But clear FS/GS.
    ; (Already done above.)

    ; Linux boot protocol: jump to setup code entry point.
    ; The setup sector starts at 0x10200 (=0x1020:0x0000), where the
    ; first bytes are "eb ??  jmp short" — that's the real entry point.
    ; Jumping to 0x1020:0x0002 would land on the HdrS magic (data!).
    jmp 0x1020:0x0000

; ------------------------------------------------------------
; read_one_sector — read 1 CD sector from LBA in EAX to 0x20000
;   Preserves: only EAX (and EBX, ECX via pusha-like). Clobbers flags.
; ------------------------------------------------------------
read_one_sector:
    push eax
    push ebx
    push ecx
    push edx
    push esi
    push edi
    push bp
    mov dword [dap+8], eax
    mov ah, 0x42
    mov dl, [boot_drive]
    mov si, dap
    int 0x13
    pop bp
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    pop eax
    ret

; ------------------------------------------------------------
disk_err:
    mov si, msg_err_disk
    call print_str
    cli
    hlt
    jmp $

not_linux:
    mov si, msg_err_hdr
    call print_str
    cli
    hlt
    jmp $

; --- print null-terminated string from DS:SI ---
print_str:
    push ax
    push bx
    push si
    mov ah, 0x0E
    mov bx, 0x0007
.loop:
    lodsb
    test al, al
    jz .done
    int 0x10
    jmp .loop
.done:
    pop si
    pop bx
    pop ax
    ret

; --- Messages ---
msg_banner   db 13, 10, 'kerneLiOS bootloader v1.0 (custom)', 13, 10, 0
msg_setup    db 'Setup... ', 0
msg_kernel   db 'Kernel... ', 0
msg_initrd   db 'Initrd... ', 0
msg_ok       db 'OK', 13, 10, 0
msg_boot     db 'Booting...', 13, 10, 0
msg_err_disk db 'DISK ERROR', 13, 10, 0
msg_err_hdr  db 'NOT LINUX KERNEL', 13, 10, 0

; --- cmdline (placed at 0x7E00 area in low memory) ---
align 4
cmdline     db 'nokaslr '
            db 'console=ttyS0,115200 console=tty0 '
            db 'init=/init root=/dev/ram0 rw '
            db 'KERNEIOS=1', 0
            times 256-($-cmdline) db 0

; --- Variables ---
align 4
boot_drive       db 0
setup_sects      db 0
setup_bytes      dw 0
setup_cd_sects   dw 0
setup_remaining  dw 0
cur_lba          dd 0
cur_dest_off     dw 0
pm_bytes_left    dd 0
pm_dest          dd 0

; --- GDT for unreal mode ---
align 8
gdt:
    dq 0                       ; null
    dq 0x00CF9A000000FFFF      ; 0x08: 4 GiB code
    dq 0x00CF92000000FFFF      ; 0x10: 4 GiB data (used as FS)
gdt_end:
gdt_desc:
    dw gdt_end - gdt - 1
    dd gdt

; --- Pad to one CD sector (2048 bytes) ---
times 2048-($-$$) db 0
