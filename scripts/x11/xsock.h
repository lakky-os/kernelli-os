/* ============================================================================
 *  xsock.h — Minimal X11 protocol library over Unix socket
 * ----------------------------------------------------------------------------
 *  No libX11 dependency. Speakes raw X11 protocol binary over
 *  /tmp/.X11-unix/X0 (or $DISPLAY).
 *
 *  This is the "socket port" for X11 libraries — everything you need to
 *  write a window manager or a GUI application from scratch.
 * ==========================================================================*/
#ifndef XSOCK_H
#define XSOCK_H

#include <stdint.h>
#include <stddef.h>

/* ---- X11 protocol constants (subset) ---- */
#define X_ConnectionSetup      0   /* not an opcode, connection setup   */
#define X_CreateWindow         1
#define X_ChangeWindowAttributes 2
#define X_GetWindowAttributes  3
#define X_DestroyWindow        4
#define X_DestroySubwindows    5
#define X_ReparentWindow       7
#define X_MapWindow            8
#define X_MapSubwindows        9
#define X_UnmapWindow          10
#define X_ConfigureWindow      12
#define X_GetGeometry          14
#define X_QueryTree            15
#define X_InternAtom           16
#define X_ChangeProperty       18
#define X_GetProperty          20
#define X_SendEvent            25
#define X_GrabPointer          26
#define X_GrabButton           28
#define X_SetInputFocus        42
#define X_GetInputFocus        43
#define X_CreatePixmap         53
#define X_FreePixmap           54
#define X_CreateGC             55
#define X_ChangeGC             56
#define X_FreeGC               60
#define X_ClearArea            61
#define X_CopyArea             62
#define X_PolyPoint            64
#define X_PolyLine             65
#define X_PolyRectangle        67
#define X_PolyFillRectangle    70
#define X_PutImage             72
#define X_ImageText8           76
#define X_CreateColormap       78
#define X_AllocColor           84
#define X_QueryExtension       98
#define X_KillClient           113

/* ---- Event types ---- */
#define EV_KeyPress            0
#define EV_KeyRelease          1
#define EV_ButtonPress         2
#define EV_ButtonRelease       3
#define EV_MotionNotify        4
#define EV_EnterNotify         5
#define EV_LeaveNotify         6
#define EV_FocusIn             7
#define EV_FocusOut            8
#define EV_Expose              10
#define EV_CreateNotify        14
#define EV_DestroyNotify       15
#define EV_UnmapNotify         16
#define EV_MapNotify           17
#define EV_MapRequest          18
#define EV_ReparentNotify      19
#define EV_ConfigureNotify     20
#define EV_ConfigureRequest    21
#define EV_GravityNotify       22
#define EV_ResizeRequest       23
#define EV_CirculateNotify     24
#define EV_CirculateRequest    25
#define EV_PropertyNotify      26
#define EV_ClientMessage       31
#define EV_MappingNotify       32

/* ---- Window attribute masks ---- */
#define WA_BackgroundPixmap    0x00000001
#define WA_BackgroundPixel     0x00000002
#define WA_BorderPixmap        0x00000004
#define WA_BorderPixel         0x00000008
#define WA_BitGravity          0x00000010
#define WA_WinGravity          0x00000020
#define WA_BackingStore        0x00000040
#define WA_BackingPlanes       0x00000080
#define WA_BackingPixel        0x00000100
#define WA_OverrideRedirect    0x00000200
#define WA_SaveUnder           0x00000400
#define WA_EventMask           0x00000800
#define WA_DoNotPropagateMask  0x00001000
#define WA_Colormap            0x00002000
#define WA_Cursor              0x00004000

/* ---- Event masks ---- */
#define EM_KeyPress            0x00000001
#define EM_KeyRelease          0x00000002
#define EM_ButtonPress         0x00000004
#define EM_ButtonRelease       0x00000008
#define EM_EnterWindow         0x00000010
#define EM_LeaveWindow         0x00000020
#define EM_PointerMotion       0x00000040
#define EM_PointerMotionHint   0x00000080
#define EM_Button1Motion       0x00000100
#define EM_Button2Motion       0x00000200
#define EM_Button3Motion       0x00000400
#define EM_Button4Motion       0x00000800
#define EM_Button5Motion       0x00001000
#define EM_ButtonMotion        0x00002000
#define EM_KeymapState         0x00004000
#define EM_Exposure            0x00008000
#define EM_VisibilityChange    0x00010000
#define EM_StructureNotify     0x00020000
#define EM_ResizeRedirect      0x00040000
#define EM_SubstructureNotify  0x00080000
#define EM_SubstructureRedirect 0x00100000
#define EM_FocusChange         0x00200000
#define EM_PropertyChange      0x00400000
#define EM_ColorMapChange      0x00800000
#define EM_OwnerGrabButton     0x01000000

/* ---- GC attribute masks ---- */
#define GC_Function            0x00000001
#define GC_PlaneMask           0x00000002
#define GC_Foreground          0x00000004
#define GC_Background          0x00000008
#define GC_LineWidth           0x00000010
#define GC_LineStyle           0x00000020
#define GC_CapStyle            0x00000040
#define GC_JoinStyle           0x00000080
#define GC_FillStyle           0x00000100
#define GC_FillRule            0x00000200
#define GC_Tile                0x00000400
#define GC_Stipple             0x00000800
#define GC_TileStippleXOrigin  0x00001000
#define GC_TileStippleYOrigin  0x00002000
#define GC_Font                0x00004000
#define GC_SubwindowMode       0x00008000
#define GC_GraphicsExposures   0x00010000
#define GC_ClipXOrigin         0x00020000
#define GC_ClipYOrigin         0x00040000
#define GC_ClipMask            0x00080000
#define GC_DashOffset          0x00100000
#define GC_DashList            0x00200000
#define GC_ArcMode             0x00400000

/* ---- Drawing functions ---- */
#define GX_clear               0
#define GX_and                 1
#define GX_andReverse          2
#define GX_copy                3
#define GX_andInverted         4
#define GX_noop                5
#define GX_xor                 6
#define GX_or                  7
#define GX_nor                 8
#define GX_equiv               9
#define GX_invert              10
#define GX_orReverse           11
#define GX_copyInverted        12
#define GX_orInverted          13
#define GX_nand                14
#define GX_set                 15

/* ---- ConfigureWindow masks ---- */
#define CW_X                   0x00000001
#define CW_Y                   0x00000002
#define CW_Width               0x00000004
#define CW_Height              0x00000008
#define CW_BorderWidth         0x00000010
#define CW_Sibling             0x00000020
#define CW_StackMode           0x00000040

/* ---- Stack modes ---- */
#define STACK_Above            0
#define STACK_Below            1
#define STACK_TopIf            2
#define STACK_BottomIf         3
#define STACK_Opposite         4

/* ---- Property modes ---- */
#define PROP_Replace           0
#define PROP_Prepend           1
#define PROP_Append            2

/* ---- Property formats ---- */
#define PROP_TYPE_STRING       31   /* STRING atom */

/* ---- Core data types ---- */
typedef uint32_t xid;           /* X11 ID: window, pixmap, gc, etc. */
typedef int32_t  xbool;
typedef uint8_t  u8;
typedef uint16_t u16;
typedef uint32_t u32;

/* ---- Connection context ---- */
typedef struct {
    int         fd;             /* socket fd                        */
    u32         resource_base;  /* first resource ID from server    */
    u32         resource_mask;  /* resource ID mask                 */
    u32         next_id;        /* next free resource ID            */
    u16         sequence;       /* request sequence number          */
    /* setup info */
    u32         root;           /* root window ID                   */
    u32         root_visual;    /* root visual ID                   */
    u16         root_width;     /* root width in pixels             */
    u16         root_height;    /* root height in pixels            */
    u32         black_pixel;    /* black pixel value                */
    u32         white_pixel;    /* white pixel value                */
    u32         default_colormap;
} xconn;

/* ---- Generic event (32 bytes, first 32 bytes common) ---- */
typedef struct {
    u8  response_type;   /* bit 7 = 0 for events, 1 for errors    */
    u8  detail;
    u16 sequence;
    u32 pad[7];          /* event-specific data follows           */
} xevent;                /* 32 bytes total                        */

/* ---- API ---- */

/* Connect to X server at $DISPLAY (or ":0" if unset).
   Returns 0 on success, -1 on error. */
int  xsock_connect(xconn *xc);

/* Close connection */
void xsock_close(xconn *xc);

/* Allocate a new XID (window, pixmap, gc, ...) */
xid  xsock_new_id(xconn *xc);

/* --- Requests --- */

/* CreateWindow
   mask = bitwise OR of WA_* constants, followed by ... values */
int  xsock_create_window(xconn *xc, xid wid, xid parent,
                         int16_t x, int16_t y, u16 w, u16 h,
                         u16 border_w, u16 depth, xid visual,
                         u32 mask, const u32 *values);

/* MapWindow */
int  xsock_map_window(xconn *xc, xid wid);

/* UnmapWindow */
int  xsock_unmap_window(xconn *xc, xid wid);

/* DestroyWindow */
int  xsock_destroy_window(xconn *xc, xid wid);

/* ConfigureWindow — mask = CW_* values, then array of values */
int  xsock_configure_window(xconn *xc, xid wid, u16 mask, const u32 *values);

/* ChangeWindowAttributes — mask = WA_* values, then array of values */
int  xsock_change_window_attributes(xconn *xc, xid wid, u32 mask, const u32 *values);

/* SetInputFocus */
int  xsock_set_input_focus(xconn *xc, xid wid);

/* CreateGC */
xid  xsock_create_gc(xconn *xc, xid drawable, u32 mask, const u32 *values);

/* ChangeGC */
int  xsock_change_gc(xconn *xc, xid gc, u32 mask, const u32 *values);

/* FreeGC */
int  xsock_free_gc(xconn *xc, xid gc);

/* Create simple GC with foreground/background */
xid  xsock_create_simple_gc(xconn *xc, xid drawable, u32 fg, u32 bg);

/* PolyFillRectangle — draw filled rectangles */
int  xsock_fill_rectangles(xconn *xc, xid drawable, xid gc,
                           const u16 *rects, int nrects);

/* PolyRectangle — draw rectangle outlines */
int  xsock_draw_rectangles(xconn *xc, xid drawable, xid gc,
                           const u16 *rects, int nrects);

/* Draw a single filled rectangle (convenience) */
int  xsock_fill_rect(xconn *xc, xid drawable, xid gc,
                     int16_t x, int16_t y, u16 w, u16 h);

/* Draw a single rectangle outline (convenience) */
int  xsock_draw_rect(xconn *xc, xid drawable, xid gc,
                     int16_t x, int16_t y, u16 w, u16 h);

/* Draw a line */
int  xsock_draw_line(xconn *xc, xid drawable, xid gc,
                     int16_t x1, int16_t y1, int16_t x2, int16_t y2);

/* Draw a point */
int  xsock_draw_point(xconn *xc, xid drawable, xid gc,
                      int16_t x, int16_t y);

/* ClearArea */
int  xsock_clear_area(xconn *xc, xid wid, int16_t x, int16_t y,
                      u16 w, u16 h, int exposures);

/* CopyArea */
int  xsock_copy_area(xconn *xc, xid src, xid gc, xid dst,
                     int16_t sx, int16_t sy, int16_t dx, int16_t dy,
                     u16 w, u16 h);

/* ImageText8 — draw a string at (x,y) */
int  xsock_text8(xconn *xc, xid drawable, xid gc,
                 int16_t x, int16_t y, const char *str, int len);

/* PutImage — put raw XY bitmap or ZPixmap data */
int  xsock_put_image(xconn *xc, xid drawable, xid gc,
                     u16 w, u16 h, int16_t dx, int16_t dy,
                     u8 depth, const u8 *data, int data_len);

/* InternAtom (returns atom, with reply) */
u32  xsock_intern_atom(xconn *xc, const char *name);

/* ChangeProperty (32-bit format only for now) */
int  xsock_change_property(xconn *xc, xid wid, u32 prop, u32 type,
                           u8 format, u8 mode, const u8 *data, int nelements);

/* QueryTree — returns parent, children[] (caller frees children) */
int  xsock_query_tree(xconn *xc, xid wid, xid *root, xid *parent,
                      xid **children, u16 *nchildren);

/* SendEvent — send a raw event to a window */
int  xsock_send_event(xconn *xc, xid wid, int propagate, u32 mask,
                      const u8 *event_data);

/* --- Event loop --- */

/* Read one event (blocking). Returns event type (0-127) or -1 on error.
   buf must be 32 bytes. */
int  xsock_next_event(xconn *xc, u8 *buf);

/* Check if there's a pending event (non-blocking) */
int  xsock_has_event(xconn *xc);

/* --- Convenience --- */

/* Create a simple top-level window with black background.
   Returns window XID. */
xid  xsock_create_simple_window(xconn *xc, xid parent,
                                int16_t x, int16_t y, u16 w, u16 h,
                                u32 bg, u32 border);

/* InternAtom wrapper that returns atom id */
u32  xsock_atom(xconn *xc, const char *name);

#endif /* XSOCK_H */
