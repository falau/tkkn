// Freestanding browser target. The game uses no filesystem, network or system calls.
#include <stddef.h>
#include <stdint.h>
#define abort() __builtin_trap()
#define assert(test) ((test) ? (void)0 : abort())
#define memset __builtin_memset
#define memcpy __builtin_memcpy

static size_t strlen(const char *s) {
    size_t n = 0;
    while (s[n])
        n++;
    return n;
}

// The original score formats use only %d, %03d and %%.
static int formatScore(char *out, const char *format, unsigned a, unsigned b) {
    char *p = out;
    while (*format) {
        if (*format++ != '%') {
            *p++ = format[-1];
        } else if (*format == '%') {
            *p++ = *format++;
        } else {
            int width = 1;
            if (*format == '0') {
                width = format[1] - '0';
                format += 2;
            }
            assert(*format == 'd');
            format++;
            char digits[10];
            int n = 0;
            do {
                digits[n++] = '0' + a % 10;
                a /= 10;
            } while (a || n < width);
            while (n)
                *p++ = digits[--n];
            a = b;
        }
    }
    *p = 0;
    return p - out;
}

#include "game.h"
#include "font.h"

static void paintText(unsigned dc, uint8_t *bytes, int len, int x, int y, int size, int width) {
    unsigned stride = dc == Banner ? 544 : Width;
    unsigned height = dc == Banner ? 16 : Height;
    uint32_t *target = dc == Banner ? &banner[0][0] : &back[0][0];
    for (int i = 0; i < len;) {
        unsigned code = bytes[i++];
        if (code >= 128 && i < len)
            code = 256 * code + bytes[i++];
        unsigned key = size * 65536 + code;
        unsigned limit = sizeof(glyphs) / sizeof(*glyphs);
        unsigned lo = 0, hi = limit;
        while (lo < hi) {
            unsigned mid = (lo + hi) / 2;
            if (glyphs[mid].key < key)
                lo = mid + 1;
            else
                hi = mid;
        }
        assert(lo < limit && glyphs[lo].key == key);
        const uint8_t *mask = ink + glyphs[lo].offset;
        int cell = code < 128 ? size / 2 : size;
        for (int j = 0; j < size; j++) {
            for (int k = 0; k < cell; k++) {
                if ((unsigned)(x + k) < stride && (unsigned)(y + j) < height) {
                    unsigned alpha = mask[j * cell + k];
                    if (alpha)
                        target[(y + j) * stride + x + k] = alpha * 0x010101;
                }
            }
        }
        x += cell;
    }
}

#define EXPORT(name) __attribute__((export_name(#name)))

EXPORT(init) void init(unsigned seed) {
    now = seed;
    startGame();
}

EXPORT(input) void input(unsigned vk, int down) {
    if (vk < 256)
        key(vk, down != 0);
}

EXPORT(status) unsigned status(void) { return paused ? 4 : state; }

EXPORT(difficulty) unsigned difficulty(void) {
    static const unsigned counts[] = {30, 50, 100, 200};
    return counts[M32(0x40a52c)];
}

EXPORT(field) void *field(void) { return ptr(Pixels); }

EXPORT(screen) void *display(void) { return screen; }

EXPORT(tick) int tick(unsigned ms) {
    advance(ms);
    if (!dirty)
        return 0;
    dirty = false;
    return 1;
}
