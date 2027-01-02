"""Create a silent, redacted Play review demo from the supplied recording.

Requires OpenCV, NumPy and ffmpeg (or imageio-ffmpeg). The two retained
segments omit the transition and the personal app switcher wallpaper.
"""

import argparse
import shutil
import subprocess

import cv2
import numpy as np


def find_ffmpeg():
    executable = shutil.which("ffmpeg")
    if executable:
        return executable
    import imageio_ffmpeg

    return imageio_ffmpeg.get_ffmpeg_exe()


def mask(image, x1, y1, x2, y2, color):
    image[y1:y2, x1:x2] = color


def dashboard(frame):
    image = frame.copy()
    navy = (67, 38, 15)
    paper = (245, 243, 240)
    mask(image, 0, 0, 576, 65, paper)
    mask(image, 35, 270, 380, 332, navy)
    mask(image, 69, 368, 265, 401, navy)
    mask(image, 350, 356, 554, 403, navy)
    mask(image, 63, 448, 263, 488, navy)
    mask(image, 325, 448, 550, 488, navy)
    for label, point, size in [
        ("Hidden", (40, 313), 0.95),
        ("Hidden", (84, 391), 0.55),
        ("Hidden", (370, 389), 0.5),
        ("Hidden", (84, 477), 0.5),
        ("Hidden", (340, 477), 0.5),
    ]:
        cv2.putText(image, label, point, cv2.FONT_HERSHEY_SIMPLEX,
                    size, (225, 215, 200), 1, cv2.LINE_AA)
    mask(image, 438, 515, 576, 595, paper)
    mask(image, 0, 595, 576, 872, paper)
    cv2.putText(image, "Chart details hidden", (158, 740),
                cv2.FONT_HERSHEY_SIMPLEX, 0.65, (105, 95, 85), 1,
                cv2.LINE_AA)
    mask(image, 0, 910, 576, 965, paper)
    cv2.putText(image, "Position details hidden", (170, 941),
                cv2.FONT_HERSHEY_SIMPLEX, 0.55, (105, 95, 85), 1,
                cv2.LINE_AA)
    mask(image, 0, 1145, 576, 1280, paper)
    return image


def switcher(frame, notification_title, header, icon):
    # The original wallpaper may contain a personal photograph. Only retain
    # the app thumbnail, and mask its chart, values and market details.
    image = np.full_like(frame, (45, 39, 33))
    image[215:985, 105:470] = frame[215:985, 105:470]
    mask(image, 105, 215, 470, 445, (245, 243, 240))
    mask(image, 105, 570, 470, 955, (245, 243, 240))
    image[190:233, 105:470] = header
    cv2.putText(image, "Portfolio details hidden", (147, 335),
                cv2.FONT_HERSHEY_SIMPLEX, 0.55, (105, 95, 85), 1,
                cv2.LINE_AA)
    cv2.putText(image, "Market details hidden", (150, 750),
                cv2.FONT_HERSHEY_SIMPLEX, 0.55, (105, 95, 85), 1,
                cv2.LINE_AA)
    # A still crop from the actual notification shows only its title. All
    # amounts and position details are covered by the opaque panel.
    if notification_title is not None:
        mask(image, 14, 70, 562, 150, (42, 37, 32))
        image[92:137, 33:78] = icon
        image[89:107, 98:194] = notification_title
        cv2.putText(image, "Details hidden", (98, 134),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, (190, 190, 190), 1,
                    cv2.LINE_AA)
    return image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("output")
    args = parser.parse_args()
    capture = cv2.VideoCapture(args.source)
    fps = capture.get(cv2.CAP_PROP_FPS)
    width = int(capture.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(capture.get(cv2.CAP_PROP_FRAME_HEIGHT))
    if not capture.isOpened() or not fps or (width, height) != (576, 1280):
        raise ValueError("Expected the supplied 576 by 1280 recording")
    capture.set(cv2.CAP_PROP_POS_MSEC, 8400)
    ok, reference = capture.read()
    if not ok:
        raise ValueError("Cannot read notification reference")
    title = reference[89:107, 98:194].copy()
    icon = reference[92:137, 33:78].copy()
    capture.set(cv2.CAP_PROP_POS_MSEC, 5500)
    ok, reference = capture.read()
    if not ok:
        raise ValueError("Cannot read app header reference")
    header = reference[190:233, 105:470].copy()
    capture.set(cv2.CAP_PROP_POS_FRAMES, 0)
    command = [
        find_ffmpeg(), "-y", "-loglevel", "error", "-f", "rawvideo",
        "-pix_fmt", "bgr24", "-s", "576x1280", "-r", "30", "-i", "-",
        "-an", "-c:v", "libx264", "-threads", "2", "-preset", "medium", "-crf", "19",
        "-pix_fmt", "yuv420p", "-movflags", "+faststart", args.output,
    ]
    encoder = subprocess.Popen(command, stdin=subprocess.PIPE)
    index = 0
    next_time = 0.0
    try:
        while True:
            ok, frame = capture.read()
            if not ok:
                break
            time = index / fps
            index += 1
            if time + 0.5 / fps < next_time:
                continue
            next_time += 1 / 30
            if 0.85 <= time < 3.45:
                result = dashboard(frame)
            elif 4.5 <= time < 9.2:
                result = switcher(frame, title if 8.15 <= time < 9.15 else None, header, icon)
            else:
                continue
            encoder.stdin.write(result.tobytes())
    finally:
        capture.release()
        encoder.stdin.close()
        status = encoder.wait()
    if status:
        raise RuntimeError(f"ffmpeg exited with code {status}")


if __name__ == "__main__":
    main()
