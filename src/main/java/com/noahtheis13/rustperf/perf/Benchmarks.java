package com.noahtheis13.rustperf.perf;

import com.noahtheis13.rustperf.nativebridge.NativeBridge;

import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import java.util.SplittableRandom;

public final class Benchmarks {
    private Benchmarks() {
    }

    public static String heightmapBench() {
        int w = 16, d = 16, h = 320, minY = -64;
        int[] blocks = new int[w * d * h];
        SplittableRandom rnd = new SplittableRandom(42);
        for (int x = 0; x < w; x++) {
            for (int z = 0; z < d; z++) {
                int top = rnd.nextInt(h);
                for (int y = 0; y <= top; y++) {
                    blocks[x + z * w + y * w * d] = 1;
                }
            }
        }

        long t0 = System.nanoTime();
        int[] nativeHm = NativeBridge.computeHeightmap(blocks, w, d, h, minY);
        long t1 = System.nanoTime();
        int[] javaHm = javaHeightmap(blocks, w, d, h, minY);
        long t2 = System.nanoTime();

        int max = 0;
        for (int v : nativeHm) {
            max = Math.max(max, v);
        }
        return String.format(
            "heightmap 16x16x320: native %.3f ms (rayon) vs java %.3f ms | max height %d | equal: %s",
            (t1 - t0) / 1e6, (t2 - t1) / 1e6, max, Arrays.equals(nativeHm, javaHm));
    }

    private static int[] javaHeightmap(int[] blocks, int w, int d, int h, int minY) {
        int[] out = new int[w * d];
        for (int x = 0; x < w; x++) {
            for (int z = 0; z < d; z++) {
                int top = -1;
                for (int y = h - 1; y >= 0; y--) {
                    if (blocks[x + z * w + y * w * d] != 0) {
                        top = y;
                        break;
                    }
                }
                out[x + z * w] = minY + top;
            }
        }
        return out;
    }

    public static String paletteBench(int size) {
        int bits = 4;
        SplittableRandom rnd = new SplittableRandom(7);
        int[] states = new int[size];
        for (int i = 0; i < size; i++) {
            states[i] = rnd.nextInt(1 << bits);
        }

        long t0 = System.nanoTime();
        long[] packed = NativeBridge.packPalette(states, bits);
        int[] roundtrip = NativeBridge.unpackPalette(packed, bits, size);
        long t1 = System.nanoTime();

        long t2 = System.nanoTime();
        Map<Integer, Integer> palette = new HashMap<>();
        for (int s : states) {
            palette.computeIfAbsent(s, k -> palette.size());
        }
        long t3 = System.nanoTime();

        double packedBytes = packed.length * 8.0;
        double rawBytes = size * 4.0;
        return String.format(
            "palette size=%d bits=%d: native pack+unpack %.3f ms vs java HashMap %.3f ms | packed %.0f B vs raw %.0f B (%.1fx smaller) | roundtrip ok: %s",
            size, bits, (t1 - t0) / 1e6, (t3 - t2) / 1e6, packedBytes, rawBytes,
            rawBytes / packedBytes, Arrays.equals(states, roundtrip));
    }

    public static String loopBench(int size, int iterations) {
        SplittableRandom rnd = new SplittableRandom(13);
        int[] data = new int[size];
        for (int i = 0; i < size; i++) {
            data[i] = rnd.nextInt(1000);
        }

        long t0 = System.nanoTime();
        long javaSum = javaLoop(data, iterations);
        long t1 = System.nanoTime();
        long t2 = System.nanoTime();
        long nativeSum = NativeBridge.nativeBench(data, iterations);
        long t3 = System.nanoTime();

        double javaMs = (t1 - t0) / 1e6;
        double nativeMs = (t3 - t2) / 1e6;
        double speedup = javaMs / Math.max(nativeMs, 1e-9);
        return String.format(
            "loop size=%d iterations=%d: native %.3f ms vs java %.3f ms (%.1fx faster) | checksums equal: %s",
            size, iterations, nativeMs, javaMs, speedup, javaSum == nativeSum);
    }

    public static String rleBench(int size) {
        SplittableRandom rnd = new SplittableRandom(99);
        int[] data = new int[size];
        int i = 0;
        while (i < size) {
            int v = rnd.nextInt(16);
            int run = Math.min(size - i, 1 + rnd.nextInt(64));
            for (int k = 0; k < run; k++) {
                data[i++] = v;
            }
        }

        long t0 = System.nanoTime();
        int[] encoded = NativeBridge.rleCompress(data);
        int[] decoded = NativeBridge.rleDecompress(encoded);
        long t1 = System.nanoTime();

        double ratio = size * 4.0 / Math.max(encoded.length * 4.0, 1.0);
        return String.format(
            "rle size=%d: native compress+decompress %.3f ms | encoded %d ints vs raw %d (%.1fx smaller) | roundtrip ok: %s",
            size, (t1 - t0) / 1e6, encoded.length, size, ratio, Arrays.equals(data, decoded));
    }

    private static long javaLoop(int[] data, int iterations) {
        long acc = 0;
        for (int i = 0; i < iterations; i++) {
            for (int v : data) {
                acc += v;
            }
        }
        return acc;
    }
}
