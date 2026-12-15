#!/usr/bin/env python3
"""Renders pictures of the assembled cabinet with a small software z-buffer."""
import os, sys
import numpy as np, trimesh
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))


def render(mesh, az, el, size=(900, 900), color=(0.86, 0.2, 0.18)):
    v = mesh.vertices - mesh.bounds.mean(axis=0)
    a, e = np.radians(az), np.radians(el)
    rz = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
    rx = np.array([[1, 0, 0], [0, np.cos(e), -np.sin(e)], [0, np.sin(e), np.cos(e)]])
    p = v @ rz.T @ rx.T                       # camera looks along +y
    n = mesh.face_normals @ rz.T @ rx.T
    s = 0.86 * min(size) / (np.ptp(p[:, [0, 2]], axis=0).max())
    xs = p[:, 0] * s + size[0] / 2
    ys = -p[:, 2] * s + size[1] / 2
    depth = p[:, 1]
    light = np.array([-0.35, -0.75, 0.55]); light /= np.linalg.norm(light)
    shade = np.clip(n @ light, 0, 1) * 0.75 + 0.25
    img = np.full((size[1], size[0], 3), 245, np.uint8)
    zb = np.full((size[1], size[0]), np.inf)
    for f, sh in zip(mesh.faces, shade):
        x, y, z = xs[f], ys[f], depth[f]
        x0, x1 = int(max(x.min(), 0)), int(min(x.max() + 1, size[0] - 1))
        y0, y1 = int(max(y.min(), 0)), int(min(y.max() + 1, size[1] - 1))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(d) < 1e-9:
            continue
        w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / d
        w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / d
        w2 = 1 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
        sub = zb[y0:y1 + 1, x0:x1 + 1]
        m = inside & (zz < sub)
        sub[m] = zz[m]
        img[y0:y1 + 1, x0:x1 + 1][m] = (np.array(color) * sh * 255).astype(np.uint8)
    return Image.fromarray(img)


if __name__ == "__main__":
    m = trimesh.load(os.path.join(HERE, "stl", "assembled_preview.stl"))
    views = [render(m, 35, 28), render(m, 145, 20), render(m, 0, 89)]
    sheet = Image.new("RGB", (2700, 900), "white")
    for i, im in enumerate(views):
        sheet.paste(im, (i * 900, 0))
    sheet.save(os.path.join(HERE, "preview.png"))
    print("saved")
