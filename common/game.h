// Shared by the native and WebAssembly builds. The host supplies text rasterization.
#include <stdint.h>
#include <stdbool.h>

// Preserve the original 32-bit data layout, including unaligned fields.
// Only fixed data, a bitmap, scratch space and a stack live in this array.
enum { Base = 0x400000, Scratch = 0x40b000, Pixels = 0x410000, Stack = 0x440000 };
static _Alignas(16) uint8_t memory[Stack - Base + 16];
static inline uint8_t *ptr(uint32_t address) {
    if (address < Base || address > Stack)
        abort();
    return memory + (address - Base);
}
typedef uint16_t u16 __attribute__((aligned(1), may_alias));
typedef uint32_t u32 __attribute__((aligned(1), may_alias));
typedef uint64_t u64 __attribute__((aligned(1), may_alias));
#define M8(a) (*ptr(a))
#define M16(a) (*(u16 *)ptr(a))
#define M32(a) (*(u32 *)ptr(a))
#define M64(a) (*(u64 *)ptr(a))
#define REG8(reg, i) (((uint8_t *)&(reg))[i])
#define REG16(reg) (*(u16 *)&(reg))
#include "tkkn.h"

#define state M32(0x40a720)
#define paused M32(0x40a51c)
#define nextTick M32(0x40a534)
#define interval M32(0x40a55c)
enum { Width = 320, Height = 240, Screen = 1, Indexed = 2, Back = 3, Banner = 4, Font = 100 };
static uint32_t now, palette[256], screen[Height][Width], back[Height][Width], banner[16][544];
static unsigned fonts[5], dcCount = 1, bitmapCount = 2;
static bool keys[256], dirty;

static void paintText(unsigned dc, uint8_t *bytes, int len, int x, int y, int size, int width);

// Shift-JIS stores a half-width character in one byte and a full-width one in two.
static int textWidth(unsigned dc, int bytes) {
    return bytes * fonts[dc] / 2;
}

static int drawText(unsigned dc, uint32_t address, int len, int x, int y, int w, int h, int flags) {
    uint8_t *bytes = ptr(address);
    if (len < 0)
        len = (int)strlen((char *)bytes);
    if (!len)
        return 0;
    int size = fonts[dc], width = textWidth(dc, len);
    if (flags & 1)
        x += (w - width) / 2;
    if (flags & 2)
        x += w - width;
    if (flags & 4)
        y += (h - size) / 2;
    paintText(dc, bytes, len, x, y, size, width);
    return size;
}

// TKKN copies rectangles from this strip using the measured byte offsets.
// Place each Japanese character and each ASCII '!' in its own fixed-width cell.
static void drawBanner(uint32_t address, int len) {
    for (int i = 0; i < len;) {
        int bytes = M8(address + i) < 0x80 ? 1 : 2;
        drawText(Banner, address + i, bytes, textWidth(Banner, i), 0, 0, 0, 0);
        i += bytes;
    }
}

static void blit(const uint32_t *a) {
    int dx = a[1], dy = a[2], sx = a[6], sy = a[7];
    for (int j = 0; j < (int)a[4]; j++) {
        int y = dy + j, v = sy + j;
        if ((unsigned)y >= Height || (unsigned)v >= Height)
            continue;
        for (int i = 0; i < (int)a[3]; i++) {
            int x = dx + i, u = sx + i;
            if ((unsigned)x >= Width)
                continue;
            uint32_t color;
            if (a[5] == Banner) {
                if ((unsigned)u >= 544 || v >= 16)
                    continue;
                color = banner[v][u];
            } else {
                if ((unsigned)u >= Width)
                    continue;
                color = a[5] == Indexed ? palette[M8(Pixels + (Height - 1 - v) * Width + u)]
                                        : back[v][u];
            }
            uint32_t *out = a[0] == Screen ? &screen[y][x] : &back[y][x];
            if (a[8] == 0xee0086)
                *out |= color;
            else
                *out = color;
        }
    }
    if (a[0] == Screen)
        dirty = true;
}

// Map the fixed set of drawing and input calls used by this build.
// Window management, scheduling and keyboard events belong to the host.
static uint32_t service(enum Service api, const uint32_t *a) {
    switch (api) {
    case API_GetDC:
        return Screen;
    case API_CreateDIBSection:
        M32(a[3]) = Pixels;
        return Indexed;
    case API_CreateCompatibleDC:
        return ++dcCount;
    case API_CreateCompatibleBitmap:
        return ++bitmapCount;
    case API_CreateFontIndirectA:
        return Font + M32(a[0]);
    case API_SelectObject: {
        if (a[1] < Font)
            return 0;
        unsigned old = fonts[a[0]];
        fonts[a[0]] = a[1] - Font;
        return Font + old;
    }
    case API_SetDIBColorTable:
        for (int i = 0; i < a[2]; i++)
            palette[i] = M32(a[3] + i * 4) & 0xffffff;
        return a[2];
    case API_BitBlt:
        blit(a);
        return 1;
    case API_PatBlt:
        memset(back, 0, sizeof(back));
        return 1;
    case API_DrawTextA: {
        const int32_t *rect = (int32_t *)ptr(a[3]);
        return drawText(a[0], a[1], a[2], rect[0], rect[1], rect[2] - rect[0], rect[3] - rect[1],
                        a[4]);
    }
    case API_TextOutA:
        if (a[0] == Banner) {
            drawBanner(a[3], a[4]);
            return 1;
        }
        return drawText(a[0], a[3], a[4], a[1], a[2], 0, 0, 0);
    case API_GetTextExtentPoint32A:
        M32(a[3]) = textWidth(a[0], a[2]);
        M32(a[3] + 4) = fonts[a[0]];
        return 1;
    case API_InvalidateRect:
        memcpy(screen, back, sizeof(back));
        dirty = true;
        return 1;
    case API_timeGetTime:
        return now;
    case API_HeapAlloc:
        assert(a[2] <= 4096);
        return Scratch;
    case API_lstrlenA:
        return (uint32_t)strlen((char *)ptr(a[0]));
    case API_lstrcpyA:
        memcpy(ptr(a[0]), ptr(a[1]), strlen((char *)ptr(a[1])) + 1);
        return a[0];
    case API_wsprintfA:
        return formatScore((char *)ptr(a[0]), (char *)ptr(a[1]), a[2], a[3]);
    case API_GetKeyState:
        return keys[a[0]] ? 0x8000 : 0;
    case API_GetKeyboardState:
        memset(ptr(a[0]), 0, 256);
        return 1;
    case API_PeekMessageA:
    case API_GetSystemMenu:
    case API_joyGetNumDevs:
    case API_DefWindowProcA:
    case API_DialogBoxParamA:
        return 0;
    default:
        return 1;
    }
}

static void message(unsigned type, unsigned code) {
    M32(Stack - 16) = 1;
    M32(Stack - 12) = type;
    M32(Stack - 8) = code;
    M32(Stack - 4) = 0;
    run(0x4013e0, Stack - 16);
}

static void startGame(void) {
    loadData();
    for (int i = 0; i < 5; i++)
        fonts[i] = 16;
    run(0x401258, Stack);
    M32(0x40a728) = 1;
    message(1, 0);
}

static void key(unsigned vk, bool down) {
    keys[vk] = down;
    message(down ? 0x100 : 0x101, vk);
    if (down && vk >= 'A' && vk <= 'Z')
        message(0x102, vk + 32);
    if (down && vk == '?')
        message(0x102, vk);
}

static void advance(unsigned ms) {
    now += ms;
    if (state != 1 || paused)
        return;
    // Keep an unlimited-speed setting playable on modern hardware.
    unsigned step = interval ? interval : 8;
    while (state == 1 && (int32_t)(now - nextTick) >= 0) {
        M32(0x40a500) = nextTick;
        run(0x402f14, Stack);
        nextTick += step;
    }
}
