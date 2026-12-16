package com.noahtheis13.rustperf.perf;

public final class FrustumUtil {
    public static final int PLANE_COUNT = 6;
    public static final int PLANE_FLOATS = 4;

    private FrustumUtil() {
    }

    public static double[] buildPlanes(double camX, double camY, double camZ,
                                       double yawRad, double pitchRad,
                                       double tanHalfHFov, double tanHalfVFov,
                                       double near, double far) {
        double sinYaw = Math.sin(yawRad);
        double cosYaw = Math.cos(yawRad);
        double sinPitch = Math.sin(pitchRad);
        double cosPitch = Math.cos(pitchRad);

        double fwdX = -sinYaw * cosPitch;
        double fwdY = -sinPitch;
        double fwdZ = cosYaw * cosPitch;

        double rightX = cosYaw;
        double rightY = 0.0;
        double rightZ = sinYaw;

        double upX = -sinYaw * sinPitch;
        double upY = cosPitch;
        double upZ = cosYaw * sinPitch;

        double[][] normals = new double[][]{
            {fwdX, fwdY, fwdZ},
            {-fwdX, -fwdY, -fwdZ},
            {rightX + tanHalfHFov * fwdX, rightY + tanHalfHFov * fwdY, rightZ + tanHalfHFov * fwdZ},
            {-rightX + tanHalfHFov * fwdX, -rightY + tanHalfHFov * fwdY, -rightZ + tanHalfHFov * fwdZ},
            {upX + tanHalfVFov * fwdX, upY + tanHalfVFov * fwdY, upZ + tanHalfVFov * fwdZ},
            {-upX + tanHalfVFov * fwdX, -upY + tanHalfVFov * fwdY, -upZ + tanHalfVFov * fwdZ},
        };

        double[] planes = new double[PLANE_COUNT * PLANE_FLOATS];
        for (int i = 0; i < PLANE_COUNT; i++) {
            double nx = normals[i][0];
            double ny = normals[i][1];
            double nz = normals[i][2];
            double len = Math.sqrt(nx * nx + ny * ny + nz * nz);
            nx /= len;
            ny /= len;
            nz /= len;
            double d = -(nx * camX + ny * camY + nz * camZ);
            if (i == 0) {
                d -= near;
            } else if (i == 1) {
                d += far;
            }
            planes[i * 4] = nx;
            planes[i * 4 + 1] = ny;
            planes[i * 4 + 2] = nz;
            planes[i * 4 + 3] = d;
        }
        return planes;
    }
}
