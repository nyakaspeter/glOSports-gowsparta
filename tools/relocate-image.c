/* SPDX-License-Identifier: GPL-3.0-only */
/* Image-only equivalent of gow-psp-recomp's PspModule.load, at the same base. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { BASE = 0x08804000, MAX_SIZE = 32 * 1024 * 1024 };
enum { R_NONE, R_16, R_32, R_REL32, R_26, R_HI16, R_LO16, R_GPREL16 };

struct relocation {
    uint32_t type, segment, offset, word;
    int valid;
};

static uint32_t read16(const uint8_t *p) {
    return p[0] | (uint32_t)p[1] << 8;
}

static uint32_t read32(const uint8_t *p) {
    return read16(p) | read16(p + 2) << 16;
}

static void write32(uint8_t *p, uint32_t value) {
    for (unsigned i = 0; i < 4; ++i)
        p[i] = (uint8_t)(value >> (i * 8));
}

static int within(size_t total, size_t offset, size_t size) {
    return offset <= total && size <= total - offset;
}

static int relocate(uint8_t *image, size_t size, const uint8_t *entries,
                    size_t count, const uint8_t *segments, size_t stride, size_t segment_count) {
    struct relocation *rels = calloc(count, sizeof(*rels));
    if (count && !rels)
        return 0;

    /* Take all words from the image before applying this section. */
    for (size_t i = 0; i < count; ++i) {
        struct relocation *r = &rels[i];
        uint32_t info = read32(entries + 8 * i + 4);
        uint32_t source = (info >> 8) & 255;
        uint64_t offset = read32(entries + 8 * i);
        r->type = info & 15;
        r->segment = (info >> 16) & 255;
        if (source >= segment_count)
            continue;
        offset += read32(segments + source * stride + 8);
        if (offset > size || size - offset < 4 || ((offset & 3) && r->type != R_32))
            continue;
        r->offset = (uint32_t)offset;
        r->word = read32(image + offset);
        r->valid = 1;
    }

    for (size_t i = 0; i < count; ++i) {
        const struct relocation *r = &rels[i];
        if (!r->valid)
            continue;
        uint32_t word = r->word;
        uint32_t to = r->segment < segment_count
            ? BASE + read32(segments + r->segment * stride + 8) : 0;
        switch (r->type) {
        case R_NONE: case R_GPREL16:
            break;
        case R_32:
            word += to;
            break;
        case R_26:
            word = (word & 0xfc000000) | ((word + (to >> 2)) & 0x03ffffff);
            break;
        case R_HI16: {
            uint32_t low = 0;
            for (size_t j = i + 1; j < count; ++j) {
                if (rels[j].valid && (rels[j].type == R_LO16 || rels[j].type == R_16)) {
                    uint32_t value = (word << 16) + (int16_t)rels[j].word + to;
                    low = ((value + 0x8000) >> 16) & 0xffff;
                    break;
                }
            }
            word = (word & 0xffff0000) | low;
            break;
        }
        case R_LO16: case R_16:
            word = (word & 0xffff0000) | ((word + to) & 0xffff);
            break;
        default:
            free(rels);
            return 0;
        }
        write32(image + r->offset, word);
    }
    free(rels);
    return 1;
}

static uint8_t *build_image(const uint8_t *elf, size_t size, size_t *image_size) {
    if (size < 52 || memcmp(elf, "\177ELF\1\1", 6) || read16(elf + 18) != 8)
        return NULL;

    size_t phoff = read32(elf + 28), shoff = read32(elf + 32);
    size_t phstride = read16(elf + 42), phcount = read16(elf + 44);
    size_t shstride = read16(elf + 46), shcount = read16(elf + 48);
    if (phstride < 32 || shstride < 40 ||
        !within(size, phoff, phstride * phcount) || !within(size, shoff, shstride * shcount))
        return NULL;

    const uint8_t *segments = elf + phoff;
    size_t length = 0;
    for (size_t i = 0; i < phcount; ++i) {
        const uint8_t *p = segments + phstride * i;
        if (read32(p) != 1)
            continue;
        size_t address = read32(p + 8), files = read32(p + 16), memory = read32(p + 20);
        if (!within(MAX_SIZE, address, memory) || files > memory || !within(size, read32(p + 4), files))
            return NULL;
        if (address + memory > length)
            length = address + memory;
    }
    uint8_t *image = length ? calloc(1, length) : NULL;
    if (!image)
        return NULL;
    for (size_t i = 0; i < phcount; ++i) {
        const uint8_t *p = segments + phstride * i;
        if (read32(p) == 1)
            memcpy(image + read32(p + 8), elf + read32(p + 4), read32(p + 16));
    }
    for (size_t i = 0; i < shcount; ++i) {
        const uint8_t *p = elf + shoff + shstride * i;
        if (read32(p + 4) != 0x700000a0)
            continue;
        size_t offset = read32(p + 16), bytes = read32(p + 20);
        if (bytes % 8 || !within(size, offset, bytes) ||
            !relocate(image, length, elf + offset, bytes / 8, segments, phstride, phcount)) {
            free(image);
            return NULL;
        }
    }
    *image_size = length;
    return image;
}

int main(int argc, char **argv) {
    if (argc != 3) {
        fprintf(stderr, "Usage: %s decrypted-eboot output-image\n", argv[0]);
        return 1;
    }
    FILE *input = fopen(argv[1], "rb");
    if (!input) {
        perror(argv[1]);
        return 1;
    }
    long length = fseek(input, 0, SEEK_END) == 0 ? ftell(input) : -1;
    uint8_t *elf = NULL;
    if (length > 0 && length <= MAX_SIZE && fseek(input, 0, SEEK_SET) == 0)
        elf = malloc((size_t)length);
    size_t image_size = 0;
    uint8_t *image = elf && fread(elf, 1, (size_t)length, input) == (size_t)length
        ? build_image(elf, (size_t)length, &image_size) : NULL;
    free(elf);
    fclose(input);
    if (!image) {
        fprintf(stderr, "Could not load the decrypted PSP executable.\n");
        return 1;
    }
    FILE *output = fopen(argv[2], "wb");
    int ok = 0;
    if (output) {
        ok = fwrite(image, 1, image_size, output) == image_size;
        ok = fclose(output) == 0 && ok;
    }
    free(image);
    if (!ok)
        fprintf(stderr, "Could not write %s.\n", argv[2]);
    return ok ? 0 : 1;
}
