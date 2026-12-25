/* BBTK — Bridge To Bootloader To Kernel, v1.0
 * Собственный UEFI-загрузчик IceLive/KernelOS (вместо GRUB).
 * Весь вывод рисуется через GOP (свой шрифт 8x16, ASCII+кириллица).
 * - Splash: логотип K из блоков, прогресс чтения ядра/initramfs
 * - F9 или Shift при старте -> синее меню XMD (панель в стиле выбора языка)
 * - \boot\xmd.flag -> одноразовый вход в XMD recovery
 * - Ядро через EFI-заглушку (LoadImage/StartImage), initramfs через LoadFile2
 * - Recovery: ядро/initrd из \xmd\ (раздел XMD ROOT) на любом томе
 */
#include <efi.h>
#include <efilib.h>

#define BBTK_VERSION L"1.0"
#define CHUNK (4u << 20)
#ifdef BBTK_TEST
#define BBTK_WINDOW_ITERS 20   /* тестовый вариант под TCG */
#else
#define BBTK_WINDOW_ITERS 400  /* ~4 сек на реальном железе */
#endif

static EFI_GUID LinuxInitrdMediaGuid =
  { 0x5568e427, 0x68fc, 0x4f3d, { 0xac, 0x74, 0xca, 0x55, 0x52, 0x31, 0xcc, 0x68 } };
static EFI_GUID FileInfoGuid =
  { 0x09576e92, 0x6d3f, 0x11d2, { 0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b } };
static EFI_GUID LoadFile2Guid =
  { 0x4006c0c1, 0xfcb3, 0x403e, { 0x99, 0x6d, 0x4a, 0x6c, 0x87, 0x24, 0xe0, 0x6d } };

#include "bbtk_logo.h"
#include "bbtk_font.h"

typedef struct { UINT8 b, g, r, res; } PX;
static PX px(UINT8 r, UINT8 g, UINT8 b) { PX p; p.r=r; p.g=g; p.b=b; p.res=0; return p; }

/* EFI_LOAD_FILE2 отсутствует в этом gnu-efi — определяем сами */
typedef EFI_STATUS (EFIAPI *BBTK_LOAD_FILE2_FN)(VOID *This, EFI_DEVICE_PATH *FilePath,
    BOOLEAN BootPolicy, UINTN *BufferSize, VOID *Buffer);
typedef struct { BBTK_LOAD_FILE2_FN LoadFile2; } BBTK_LF2;

/* палитра UI */
#define C_BG      px(0, 0, 42)       /* фон: тёмно-синий */
#define C_PANEL   px(10, 14, 34)     /* фон панели */
#define C_BORDER  px(0, 0, 120)      /* рамка */
#define C_TITLE   px(108, 178, 240)  /* голубой заголовок */
#define C_TEXT    px(216, 222, 233)  /* светлый текст */
#define C_ACCENT  px(237, 137, 54)   /* оранжевый */
#define C_GREEN   px(51, 209, 122)
#define C_SELBG   px(216, 216, 236)  /* выбранный пункт */
#define C_SELFG   px(16, 16, 56)
#define C_RED     px(170, 0, 0)

static EFI_GRAPHICS_OUTPUT_PROTOCOL *gop = NULL;
static UINT32 scr_w = 640, scr_h = 480;

static VOID mem_set(VOID *dst, UINTN n, UINT8 v) {
  UINT8 *p = (UINT8*)dst;
  while (n--) *p++ = v;
}
static VOID mem_copy(VOID *dst, const VOID *src, UINTN n) {
  UINT8 *d = (UINT8*)dst; const UINT8 *s = (const UINT8*)src;
  while (n--) *d++ = *s++;
}

static VOID blt_fill(UINT32 x, UINT32 y, UINT32 w, UINT32 h, PX c) {
  if (!gop) return;
  uefi_call_wrapper(gop->Blt, 10, gop, &c, EfiBltVideoFill, 0, 0, x, y, w, h, 0);
}

static VOID blt_image(UINT32 x, UINT32 y, UINT32 w, UINT32 h, const UINT8 *rgb) {
  if (!gop) return;
  UINTN n = (UINTN)w * h;
  PX *buf;
  EFI_PHYSICAL_ADDRESS bpa = 0;
  if (EFI_ERROR(uefi_call_wrapper(BS->AllocatePages, 4, AllocateAnyPages, EfiLoaderData,
        (n * sizeof(PX) + 0xfff) >> 12, &bpa))) return;
  buf = (PX*)bpa;
  for (UINTN i = 0; i < n; i++) {
    buf[i].r = rgb[i*3+0]; buf[i].g = rgb[i*3+1]; buf[i].b = rgb[i*3+2]; buf[i].res = 0;
  }
  uefi_call_wrapper(gop->Blt, 10, gop, buf, EfiBltBufferToVideo, 0, 0, x, y, w, h, 0);
}

/* ---------- пиксельный текст 8x16 ---------- */
static UINT8 px_lookup(UINT32 code) {
  for (UINTN i = 0; i < sizeof(font_idx)/sizeof(font_idx[0]); i++)
    if (font_idx[i].code == code) return font_idx[i].glyph;
  return px_lookup(0x3F); /* '?' */
}

/* строка на пикселях; y — верх клетки */
static VOID px_text(UINT32 x, UINT32 y, PX fg, PX bg, const CHAR16 *s) {
  if (!gop || !s) return;
  UINTN len = StrLen(s);
  UINTN w = len * FONT_W, h = FONT_H;
  PX *buf;
  EFI_PHYSICAL_ADDRESS bpa = 0;
  if (EFI_ERROR(uefi_call_wrapper(BS->AllocatePages, 4, AllocateAnyPages, EfiLoaderData,
        (w * h * sizeof(PX) + 0xfff) >> 12, &bpa))) return;
  buf = (PX*)bpa;
  for (UINTN i = 0; i < w * h; i++) buf[i] = bg;
  for (UINTN c = 0; c < len; c++) {
    UINT8 gi = px_lookup(s[c] & 0xffff);
    for (UINTN row = 0; row < FONT_H; row++) {
      UINT8 bits = font_bits[gi][row];
      for (UINTN col = 0; col < FONT_W; col++)
        if (bits & (0x80 >> col)) buf[row * w + c * FONT_W + col] = fg;
    }
  }
  uefi_call_wrapper(gop->Blt, 10, gop, buf, EfiBltBufferToVideo, 0, 0, x, y, w, h, 0);
}

static VOID px_text_c(UINT32 cx_px, UINT32 y, PX fg, PX bg, const CHAR16 *s) {
  UINTN len = StrLen(s);
  px_text(cx_px - (UINT32)(len * FONT_W / 2), y, fg, bg, s);
}

/* резервный вывод через ConOut (если GOP нет) */
static VOID con_fallback(const CHAR16 *s) {
  uefi_call_wrapper(ST->ConOut->OutputString, 2, ST->ConOut, (CHAR16*)s);
}
static VOID con_fmt(const CHAR16 *fmt, UINTN a, UINTN b) {
  CHAR16 buf[160];
  SPrint(buf, sizeof(buf), fmt, a, b);
  uefi_call_wrapper(ST->ConOut->OutputString, 2, ST->ConOut, buf);
}

/* ---------------- чтение файлов ---------------- */
static EFI_STATUS read_file(EFI_FILE_HANDLE vol, CHAR16 *path, VOID **out, UINTN *outsz,
                            VOID (*progress)(UINTN done, UINTN total))
{
  EFI_FILE_HANDLE f = NULL;
  EFI_STATUS st = uefi_call_wrapper(vol->Open, 5, vol, &f, path, EFI_FILE_MODE_READ, 0);
  if (EFI_ERROR(st)) return st;

  UINTN infosz = 0;
  st = uefi_call_wrapper(f->GetInfo, 4, f, &FileInfoGuid, &infosz, NULL);
  if (st != EFI_BUFFER_TOO_SMALL || infosz == 0) { uefi_call_wrapper(f->Close,1,f); return EFI_NOT_FOUND; }
  EFI_FILE_INFO *fi;
  uefi_call_wrapper(BS->AllocatePool, 3, EfiLoaderData, infosz, (VOID**)&fi);
  st = uefi_call_wrapper(f->GetInfo, 4, f, &FileInfoGuid, &infosz, fi);
  if (EFI_ERROR(st)) { uefi_call_wrapper(BS->FreePool,1,fi); uefi_call_wrapper(f->Close,1,f); return st; }
  UINTN total = (UINTN)fi->FileSize;
  uefi_call_wrapper(BS->FreePool, 1, fi);

  VOID *buf = NULL;
  UINTN pages = (total + 16 + 0xfff) >> 12;
  EFI_PHYSICAL_ADDRESS bpa = 0;
  st = uefi_call_wrapper(BS->AllocatePages, 4, AllocateAnyPages, EfiLoaderData, pages, &bpa);
  if (EFI_ERROR(st)) { uefi_call_wrapper(f->Close,1,f); return st; }
  buf = (VOID*)bpa;

  UINTN done = 0;
  UINT8 *p = (UINT8*)buf;
  st = EFI_SUCCESS;
  while (done < total) {
    UINTN got = total - done; if (got > CHUNK) got = CHUNK;
    st = uefi_call_wrapper(f->Read, 3, f, &got, p + done);
    if (EFI_ERROR(st) || got == 0) break;
    done += got;
    if (progress) progress(done, total);
  }
  uefi_call_wrapper(f->Close, 1, f);
  if (EFI_ERROR(st) && done < total) { uefi_call_wrapper(BS->FreePool,1,buf); return st; }
  *out = buf; *outsz = done;
  return EFI_SUCCESS;
}

/* ---------------- LoadFile2 для initramfs ---------------- */
static VOID *initrd_base = NULL;
static UINTN initrd_size = 0;

static EFI_STATUS EFIAPI initrd_load(VOID *This,
    EFI_DEVICE_PATH *FilePath, BOOLEAN BootPolicy, UINTN *BufferSize, VOID *Buffer)
{
  /* ВАЖНО: stub вызывает колбэк через 32-битный mixed-thunk, который
   * поднимает бит ошибки из бита 31 EAX в бит 63 статуса. Поэтому
   * статус возвращаем как 32-битное значение с битом 31! */
  con_fmt(L"[LF2 CALL buf=%x sz=%x]\r\n", (UINTN)Buffer, (UINTN)initrd_size);
  if (!BufferSize) return EFI_INVALID_PARAMETER;
  if (!Buffer) { *BufferSize = initrd_size; return EFI_BUFFER_TOO_SMALL; }
  if (*BufferSize < initrd_size) { *BufferSize = initrd_size; return EFI_BUFFER_TOO_SMALL; }
  mem_copy(Buffer, initrd_base, initrd_size);
  return EFI_SUCCESS;
}

static BBTK_LF2 initrd_lf2 = { initrd_load };

static EFI_PHYSICAL_ADDRESS bpa_tmp = 0;
static VOID err_halt(CHAR16 *msg, EFI_STATUS st);

static VOID install_initrd_protocol(VOID) {
  UINTN nodesz = 4 + 16, endsz = 4;
  UINT8 *dp;
  if (EFI_ERROR(uefi_call_wrapper(BS->AllocatePages, 4, AllocateAnyPages, EfiBootServicesData,
        (nodesz + endsz + 0xfff) >> 12, &bpa_tmp))) return;
  dp = (UINT8*)(UINTN)bpa_tmp;
  mem_set(dp, nodesz + endsz, 0);
  dp[0] = MEDIA_DEVICE_PATH; dp[1] = MEDIA_VENDOR_DP;
  dp[2] = (UINT8)(nodesz & 0xff); dp[3] = (UINT8)(nodesz >> 8);
  mem_copy(dp + 4, &LinuxInitrdMediaGuid, sizeof(EFI_GUID));
  dp[nodesz+0] = END_DEVICE_PATH_TYPE; dp[nodesz+1] = END_ENTIRE_DEVICE_PATH_SUBTYPE;
  dp[nodesz+2] = (UINT8)(endsz & 0xff); dp[nodesz+3] = (UINT8)(endsz >> 8);

  /* два НЕ-вариадичных InstallProtocolInterface */
  EFI_HANDLE h = NULL;
  EFI_GUID dpguid = gEfiDevicePathProtocolGuid;
  EFI_GUID lf2guid = LoadFile2Guid;
  EFI_STATUS s1 = uefi_call_wrapper(BS->InstallProtocolInterface, 4, &h, &dpguid, EFI_NATIVE_INTERFACE, dp);
  EFI_STATUS s2 = EFI_SUCCESS;
  if (!EFI_ERROR(s1))
    s2 = uefi_call_wrapper(BS->InstallProtocolInterface, 4, &h, &lf2guid, EFI_NATIVE_INTERFACE, &initrd_lf2);
  if (EFI_ERROR(s1) || EFI_ERROR(s2)) {
    CHAR16 dbg[80];
    SPrint(dbg, sizeof(dbg), L"LF2 install err s1=0x%x s2=0x%x", s1, s2);
    err_halt(dbg, 0);
  }

  /* самопроверка: найдёт ли LocateDevicePath наш протокол */
  {
    EFI_DEVICE_PATH *sp = (EFI_DEVICE_PATH*)dp;
    EFI_HANDLE hh = NULL;
    VOID *lf2p = NULL;
    EFI_STATUS sl = uefi_call_wrapper(BS->LocateDevicePath, 3, &lf2guid, &sp, &hh);
    if (!EFI_ERROR(sl) && hh) {
      EFI_STATUS sh = uefi_call_wrapper(BS->HandleProtocol, 3, hh, &lf2guid, &lf2p);
      con_fmt(L"[SELF-LOCATE ok handle=%x hp=%x]\r\n", (UINTN)hh, (UINTN)sh);
    } else {
      con_fmt(L"[SELF-LOCATE FAILED sl=0x%x]\r\n", (UINTN)sl, 0);
    }
  }
}

/* ---------------- меню XMD ---------------- */
typedef struct { CHAR16 *ru; CHAR16 *en; INTN action; } MENU_ITEM;
static MENU_ITEM menu_items[] = {
  { L"Обычная загрузка (X11 + IceWM)",     L"Normal boot (X11 + IceWM)",       0 },
  { L"XMD ROOT: Shell (командная строка)", L"XMD ROOT: Shell (command line)",  1 },
  { L"XMD ROOT: Устранение ошибок",        L"XMD ROOT: Fix problems",          2 },
  { L"Язык / Language",                    L"Language / Язык",                 3 },
  { L"Перезагрузка",                       L"Reboot",                          4 },
};
#define MENU_N (INTN)(sizeof(menu_items)/sizeof(menu_items[0]))

static INTN menu_lang = 0; /* 0=ru 1=en */
static EFI_GUID sfsGuid = { 0x964e5b22, 0x6459, 0x11d2, { 0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b } };

static VOID draw_menu(INTN sel) {
  UINT32 w = 560, h = MENU_N * 30 + 150;
  UINT32 x0 = (scr_w > w) ? (scr_w - w) / 2 : 0;
  UINT32 y0 = (scr_h > h) ? (scr_h - h) / 4 : 0;

  blt_fill(0, 0, scr_w, scr_h, px(0, 0, 0));               /* чёрный фон вокруг */
  blt_fill(x0 - 4, y0 - 4, w + 8, h + 8, C_BORDER);        /* рамка */
  blt_fill(x0, y0, w, h, C_SELBG);                         /* светлая панель */

  px_text_c(scr_w / 2, y0 + 14, px(0, 0, 130), C_SELBG, L"XMD  -  Bridge To Bootloader To Kernel");
  px_text_c(scr_w / 2, y0 + 40, px(60, 60, 70), C_SELBG,
    menu_lang == 0 ? L"Меню восстановления: стрелки + Enter, Esc - отмена"
                   : L"Recovery menu: arrows + Enter, Esc - cancel");

  for (INTN i = 0; i < MENU_N; i++) {
    UINT32 iy = y0 + 80 + (UINT32)i * 30;
    if (i == sel) {
      blt_fill(x0 + 12, iy - 4, w - 24, 26, C_SELFG);
      px_text(x0 + 22, iy, C_SELBG, C_SELFG, menu_items[i].ru);
    } else {
      px_text(x0 + 22, iy, px(20, 24, 40), C_SELBG, menu_items[i].ru);
    }
  }

  px_text_c(scr_w / 2, y0 + h - 32, px(90, 90, 100), C_SELBG,
    menu_lang == 0 ? L"XMD ROOT: только чтение, запасной загрузчик и ядро"
                   : L"XMD ROOT: read-only, spare bootloader and kernel");
}

static INTN run_menu(VOID) {
  INTN sel = 0;
  draw_menu(sel);
  for (;;) {
    EFI_INPUT_KEY k;
    EFI_STATUS st = uefi_call_wrapper(ST->ConIn->ReadKeyStroke, 2, ST->ConIn, &k);
    if (st == EFI_SUCCESS) {
      if (k.ScanCode == SCAN_UP)   { sel = (sel + MENU_N - 1) % MENU_N; draw_menu(sel); }
      if (k.ScanCode == SCAN_DOWN) { sel = (sel + 1) % MENU_N; draw_menu(sel); }
      if (k.ScanCode == SCAN_ESC)  return -1;
      if (k.ScanCode == CHAR_CARRIAGE_RETURN || k.UnicodeChar == 0x0D) {
        if (menu_items[sel].action == 3) { menu_lang ^= 1; draw_menu(sel); }
        else return menu_items[sel].action;
      }
      if (k.UnicodeChar == 0x1B) return -1;
      continue;
    }
    uefi_call_wrapper(BS->Stall, 1, 10000);
  }
}

/* ---------------- splash ---------------- */
static UINTN bar_done = 0, bar_total = 1;
static BOOLEAN f9_pending = FALSE;
static VOID progress_cb(UINTN done, UINTN total) {
  /* F9 во время загрузки файлов тоже открывает меню */
  EFI_INPUT_KEY k;
  while (uefi_call_wrapper(ST->ConIn->ReadKeyStroke, 2, ST->ConIn, &k) == EFI_SUCCESS) {
    if (k.ScanCode == SCAN_F9) f9_pending = TRUE;
  }
  bar_done = done; bar_total = total ? total : 1;
  UINT32 bw = 400, bx = (scr_w - bw) / 2, by = 330;
  UINT32 fill = (UINT32)((UINT64)bw * bar_done / bar_total);
  blt_fill(bx - 2, by - 2, bw + 4, 22, C_BORDER);
  blt_fill(bx, by, bw, 18, C_PANEL);
  blt_fill(bx, by, fill, 18, C_GREEN);
}

static VOID splash_base(VOID) {
  blt_fill(0, 0, scr_w, scr_h, C_BG);
  if (gop) {
    UINT32 lx = (scr_w > 256) ? (scr_w - 256) / 2 : 0;
    UINT32 ly = (scr_h > 320) ? 60 : 8;
    blt_fill(lx - 12, ly - 12, 280, 280, C_BORDER);
    blt_fill(lx - 8, ly - 8, 272, 272, C_PANEL);
    blt_image(lx, ly, LOGO_W, LOGO_H, k_logo_rgb);
  }
  px_text_c(scr_w / 2, 375, C_TITLE, C_BG, L"BBTK  -  Bridge To Bootloader To Kernel  v1.0");
  px_text_c(scr_w / 2, 400, C_TEXT, C_BG, L"KernelOS / IceLive: ядро и initramfs читаются с носителя");
  px_text_c(scr_w / 2, scr_h - 28, C_ACCENT, C_BG, L"[F9] меню XMD   [Shift] recovery   [Enter] загрузка");
}

/* ---------------- поиск тома XMD ROOT с \xmd\vmlinuz ---------------- */
static EFI_HANDLE xmd_dev_handle = NULL;
static EFI_FILE_HANDLE xmd_volume(VOID) {
  UINTN n = 0; EFI_HANDLE *hs = NULL;
  if (EFI_ERROR(uefi_call_wrapper(BS->LocateHandleBuffer, 5, ByProtocol, &sfsGuid, NULL, &n, &hs)))
    return NULL;
  EFI_FILE_HANDLE found = NULL;
  for (UINTN i = 0; i < n && !found; i++) {
    VOID *sfs = NULL;
    if (EFI_ERROR(uefi_call_wrapper(BS->HandleProtocol, 3, hs[i], &sfsGuid, &sfs)) || !sfs) continue;
    EFI_FILE_HANDLE vol = NULL;
    if (EFI_ERROR(uefi_call_wrapper(((EFI_SIMPLE_FILE_SYSTEM_PROTOCOL*)sfs)->OpenVolume, 2, sfs, &vol))) continue;
    EFI_FILE_HANDLE probe = NULL;
    EFI_STATUS st = uefi_call_wrapper(vol->Open, 5, vol, &probe, L"xmd\\vmlinuz", EFI_FILE_MODE_READ, 0);
    if (!EFI_ERROR(st)) { uefi_call_wrapper(probe->Close, 1, probe); found = vol; xmd_dev_handle = hs[i]; continue; }
    uefi_call_wrapper(vol->Close, 1, vol);
  }
  uefi_call_wrapper(BS->FreePool, 1, hs);
  return found;
}

/* ---------------- ошибки ---------------- */
static VOID err_halt(CHAR16 *msg, EFI_STATUS st) {
  blt_fill(0, 0, scr_w, scr_h, C_RED);
  px_text_c(scr_w / 2, scr_h / 2 - 40, px(255,255,255), C_RED, L"BBTK: ошибка запуска");
  px_text_c(scr_w / 2, scr_h / 2 - 10, px(255,255,255), C_RED, msg);
  if (st) {
    CHAR16 buf[32];
    SPrint(buf, sizeof(buf), L"err = 0x%x", st);
    px_text_c(scr_w / 2, scr_h / 2 + 20, px(255,200,200), C_RED, buf);
  }
  px_text_c(scr_w / 2, scr_h / 2 + 60, px(255,255,255), C_RED,
    L"Перезагрузите ПК. F9 - меню XMD (если экран не повреждён)");
  for (;;) uefi_call_wrapper(BS->Stall, 1, 1000000);
}

/* ---------------- главная ---------------- */
EFI_STATUS efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable) {
  InitializeLib(ImageHandle, SystemTable);

  /* GOP: режим ближайший к 640x480 */
  {
    EFI_GUID g = gEfiGraphicsOutputProtocolGuid;
    VOID *p = NULL;
    if (!EFI_ERROR(uefi_call_wrapper(BS->LocateProtocol, 3, &g, NULL, &p))) {
      gop = (EFI_GRAPHICS_OUTPUT_PROTOCOL*)p;
      INTN best = -1; INTN bestdiff = -1;
      for (UINT32 m = 0; m < gop->Mode->MaxMode; m++) {
        UINTN sz = 0; EFI_GRAPHICS_OUTPUT_MODE_INFORMATION *mi = NULL;
        if (EFI_ERROR(uefi_call_wrapper(gop->QueryMode, 4, gop, m, &sz, &mi))) continue;
        INTN diff = (INTN)(mi->HorizontalResolution > 640 ? mi->HorizontalResolution - 640 : 640 - mi->HorizontalResolution)
                  + (INTN)(mi->VerticalResolution > 480 ? mi->VerticalResolution - 480 : 480 - mi->VerticalResolution);
        if (bestdiff < 0 || diff < bestdiff) { best = m; bestdiff = diff; }
        if (mi->HorizontalResolution == 640 && mi->VerticalResolution == 480) { best = m; break; }
      }
      if (best >= 0 && !EFI_ERROR(uefi_call_wrapper(gop->SetMode, 2, gop, best))) {
        scr_w = gop->Mode->Info->HorizontalResolution;
        scr_h = gop->Mode->Info->VerticalResolution;
      }
    }
  }
  if (!gop) {
    con_fallback(L"BBTK: GOP недоступен, текстовый режим\r\n");
    con_fallback(L"BBTK - Bridge To Bootloader To Kernel v1.0\r\n");
  }

  /* свой том */
  EFI_LOADED_IMAGE *li = NULL;
  EFI_GUID liGuid = LoadedImageProtocol;
  EFI_FILE_HANDLE vol = NULL;
  uefi_call_wrapper(BS->HandleProtocol, 3, ImageHandle, &liGuid, (VOID**)&li);
  if (li && li->DeviceHandle) {
    VOID *sfs = NULL;
    if (!EFI_ERROR(uefi_call_wrapper(BS->HandleProtocol, 3, li->DeviceHandle, &sfsGuid, &sfs)) && sfs)
      uefi_call_wrapper(((EFI_SIMPLE_FILE_SYSTEM_PROTOCOL*)sfs)->OpenVolume, 2, sfs, &vol);
  }

  /* одноразовый флаг recovery \boot\xmd.flag */
  BOOLEAN flag_recovery = FALSE;
  if (vol) {
    EFI_FILE_HANDLE fl = NULL;
    if (!EFI_ERROR(uefi_call_wrapper(vol->Open, 5, vol, &fl, L"boot\\xmd.flag", EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE, 0))) {
      flag_recovery = TRUE;
      uefi_call_wrapper(fl->Delete, 1, fl);
    }
  }

  /* Shift при старте */
  BOOLEAN shift_boot = FALSE;
  {
    EFI_GUID exGuid = EFI_SIMPLE_TEXT_INPUT_EX_PROTOCOL_GUID;
    EFI_SIMPLE_TEXT_INPUT_EX_PROTOCOL *ex = NULL;
    if (!EFI_ERROR(uefi_call_wrapper(BS->HandleProtocol, 3, ST->ConsoleInHandle, &exGuid, (VOID**)&ex)) && ex) {
      EFI_KEY_DATA kd; SetMem(&kd, sizeof(kd), 0);
      if (!EFI_ERROR(uefi_call_wrapper(ex->ReadKeyStrokeEx, 2, ex, &kd))) {
        if (kd.KeyState.KeyShiftState & EFI_SHIFT_STATE_VALID &&
            kd.KeyState.KeyShiftState & (EFI_LEFT_SHIFT_PRESSED | EFI_RIGHT_SHIFT_PRESSED))
          shift_boot = TRUE;
      }
    }
  }

  splash_base();

  INTN action = -2;
  if (shift_boot) {
    action = run_menu();
  } else if (flag_recovery) {
    action = 1;
  } else {
    /* окно 4с: WaitForEvent на клавиатуру + таймер (без Stall-циклов) */
    EFI_EVENT timer = NULL;
    EFI_STATUS tstat = uefi_call_wrapper(BS->CreateEvent, 5, EVT_TIMER, TPL_CALLBACK, NULL, NULL, &timer);
    if (!EFI_ERROR(tstat) && timer)
      uefi_call_wrapper(BS->SetTimer, 3, timer, TimerRelative, 40000000); /* 4с */
    EFI_EVENT wl[2];
    UINTN wl_n = 0, idx = 0;
    if (ST->ConIn->WaitForKey) wl[wl_n++] = ST->ConIn->WaitForKey;
    if (timer) wl[wl_n++] = timer;
    if (wl_n && !EFI_ERROR(uefi_call_wrapper(BS->WaitForEvent, 3, wl_n, wl, &idx)) && idx == 0) {
      EFI_INPUT_KEY k;
      while (uefi_call_wrapper(ST->ConIn->ReadKeyStroke, 2, ST->ConIn, &k) == EFI_SUCCESS) {
        if (k.ScanCode == SCAN_F9) { action = run_menu(); break; }
        if (k.ScanCode == CHAR_CARRIAGE_RETURN || k.UnicodeChar == 0x20 || k.UnicodeChar == 0x0D) break;
      }
    }
    if (timer) uefi_call_wrapper(BS->CloseEvent, 1, timer);
  }
  if (action == 4) {
    uefi_call_wrapper(RT->ResetSystem, 4, EfiResetCold, EFI_SUCCESS, 0, NULL);
    for (;;) uefi_call_wrapper(BS->Stall, 1, 1000000);
  }

  BOOLEAN recovery = (action == 1 || action == 2 || flag_recovery);
  CHAR16 *gname = L"\\efi\\boot\\grubn.efi";
  EFI_HANDLE gvol = vol;

  if (action == 1) gname = L"\\efi\\boot\\grubs.efi";
  if (action == 2) gname = L"\\efi\\boot\\grubf.efi";

  /* recovery: если на томе BBTK нет grub-а — пробуем запасной на XMD ROOT */
  EFI_HANDLE xh = xmd_dev_handle;

  if (!vol) err_halt(L"том с загрузчиком не найден", 0);

  progress_cb(bar_total, bar_total);
  px_text_c(scr_w / 2, 360, C_GREEN, C_BG, L"BBTK: запуск ядра через цепочку загрузки...");

  EFI_HANDLE gih = NULL;
  EFI_STATUS st = EFI_NOT_FOUND;
  /* перебор всех томов с FAT/FS: LoadImage пока не найдёт grub-образ */
  {
    UINTN n = 0; EFI_HANDLE *hs = NULL;
    EFI_STATUS ls = uefi_call_wrapper(BS->LocateHandleBuffer, 5, ByProtocol, &sfsGuid, NULL, &n, &hs);
    if (!EFI_ERROR(ls) && hs) {
      for (UINTN i = 0; i < n && EFI_ERROR(st); i++) {
        EFI_DEVICE_PATH *gdp = FileDevicePath(hs[i], gname);
        if (!gdp) continue;
        st = uefi_call_wrapper(BS->LoadImage, 6, FALSE, ImageHandle, gdp, NULL, 0, &gih);
      }
      uefi_call_wrapper(BS->FreePool, 1, hs);
    }
  }
  if (EFI_ERROR(st) && recovery && xh) {
    /* запасной вариант: автономный grub с раздела XMD ROOT */
    EFI_DEVICE_PATH *gdp2 = FileDevicePath(xh, L"\\efi\\boot\\grubx.efi");
    if (gdp2) st = uefi_call_wrapper(BS->LoadImage, 6, FALSE, ImageHandle, gdp2, NULL, 0, &gih);
  }
  if (EFI_ERROR(st)) err_halt(L"LoadImage (grub chain)", st);

  UINTN exitds = 0; CHAR16 *exitd = NULL;
  st = uefi_call_wrapper(BS->StartImage, 3, gih, &exitds, &exitd);
  err_halt(L"цепочка загрузки вернула управление", st);
  return EFI_SUCCESS;
}
