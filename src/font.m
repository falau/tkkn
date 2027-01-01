// Render only the glyphs used by this build into grayscale masks for the offline page.
#include "game.m"

static void collect(NSMutableSet *glyphs, unsigned address, int size) {
    while (M8(address)) {
        int code = M8(address++);
        if (code >= 128)
            code = code * 256 + M8(address++);
        [glyphs addObject:@(size * 65536 + code)];
    }
}

int main(int argc, char **argv) {
    if (argc != 2)
        return 1;
    @autoreleasepool {
        startGame();
        // Keep a native reference for comparing the final web overlays at build time.
        FILE *reference = fopen(argv[1], "wb");
        if (!reference || fwrite(banner, sizeof(banner), 1, reference) != 1)
            return 1;
        fclose(reference);
        NSMutableSet *glyphs = [NSMutableSet set];
        for (int c = 32; c <= 126; c++)
            [glyphs addObject:@(16 * 65536 + c)];
        for (unsigned a = 0x408000; a < 0x40819d; a += strlen((char *)ptr(a)) + 1) {
            int size = a == 0x408000 || a == 0x40813f  ? 80
                       : a == 0x40812f                 ? 20
                       : a >= 0x408077 && a < 0x40812f ? 14
                                                       : 16;
            collect(glyphs, a, size);
        }
        // Each eight-byte rank record selects four pieces of text. The third fills the screen.
        for (unsigned r = 0x4051f8; r < 0x405450; r += 8) {
            for (int j = 4; j < 8; j++) {
                unsigned addr = M32(0x40a2d0 + 4 * M8(r + j));
                if (addr) {
                    int size = j == 6 ? MIN(80, 640 / strlen((char *)ptr(addr))) : 16;
                    collect(glyphs, addr, size);
                }
            }
        }
        unsigned offset = 0;
        puts("static const struct { unsigned key, offset; } glyphs[] = {");
        NSArray *order = [glyphs.allObjects sortedArrayUsingSelector:@selector(compare:)];
        for (NSNumber *item in order) {
            unsigned key = item.unsignedIntValue, size = key >> 16;
            printf("{%u,%u},\n", key, offset);
            offset += size * ((key & 65535) < 128 ? size / 2 : size);
        }
        puts("};\nstatic const unsigned char ink[] = {");
        for (NSNumber *item in order) {
            int key = item.intValue, size = key >> 16, code = key & 65535;
            uint8_t bytes[] = {code >> 8, code & 255};
            int width = code < 128 ? size / 2 : size;
            memset(back, 0, sizeof(back));
            paintText(Back, bytes + (code < 128), code < 128 ? 1 : 2, 0, 0, size, width);
            for (int y = 0; y < size; y++) {
                for (int x = 0; x < width; x++)
                    printf("%u,", back[y][x] & 255);
                puts("");
            }
        }
        puts("};");
    }
}
