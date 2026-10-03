"""M5 capacity experiment; measured frame time comes from pin-level RTL fixture.
No physical TF measurements or 30 FPS production support are implied.
"""
import argparse
import json
import math
from pathlib import Path


def analyze(frame_ms):
    bmp_bytes = 921654
    measured = bmp_bytes / (frame_ms / 1000)
    spi_ceiling = 25_000_000 / 8
    entries = []
    for fps in (1, 2, 4, 6, 8, 30):
        entries.append({'fps': fps, 'rgb24_Bps': 640 * 480 * 3 * fps,
                        'rgb565_Bps': 640 * 480 * 2 * fps,
                        'load_fraction_at_measured_time': fps * frame_ms / 1000,
                        'full_rgb24_frame_window_ok': fps * frame_ms <= 1000})
    # Deterministic 30 FPS overload experiment: one serial producer, latest whole
    # frame commit at the next 60 Hz display boundary. No incomplete frame commit.
    ready_ms = frame_ms; commits = [];misses = 0
    for target in range(30):
        deadline = (target + 1) * 1000 / 30
        if ready_ms <= deadline:
            commit = math.ceil(deadline / 16.8) * 16.8
            commits.append(commit)
            ready_ms = commit + frame_ms
        else:
            misses += 1
    return {'scope': 'bandwidth ceiling + serial service simulation, NOT real-card/30FPS board acceptance',
            'fixture_frame_ms': frame_ms, 'fixture_Bps': measured,
            'physical_TF_Bps': None, 'SPI_clock_Hz': 25000000,
            'SPI_payload_ceiling_Bps': spi_ceiling, 'bytes_per_BMP': bmp_bytes,
            'frame_sectors': 1801, 'SDRAM_word_bytes_per_frame': 307200 * 4,
            'framebuffer_banks': 2, 'framebuffer_bytes': 2 * 307200 * 4,
            'SDRAM_bytes_total': 2 * 1024 * 1024 * 4,
            'SDRAM_read_Bps': 307200 * (25000000 / (800 * 525)) * 4,
            'SDRAM_write_Bps_at_2FPS': 307200 * 4 * 2,
            'PCM_TF_Bps': 48000 * 2, 'rates': entries,
            'experiment_30fps': {'requested_frames': 30, 'missed_windows': misses,
                                 'complete_frame_windows': len(commits),
                                 'full_rgb24_possible': False, 'full_rgb565_possible': False},
            'partial_160x120_30fps_rgb24_Bps': 160 * 120 * 3 * 30,
            'partial_160x120_30fps_plus_PCM_Bps': 160 * 120 * 3 * 30 + 96000,
            'partial_30fps_status': 'bandwidth plausible; partial decoder/addressing not implemented',
            'RGB565_status': 'size calculation only; official decoder and 32-bit SDRAM layout unchanged',
            'formal_mode': 'TITLE 2FPS BMP24; static PLAY with real-time music visual'}


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('--frame-ms', type=float, required=True)
    p.add_argument('--output', type=Path, required=True)
    a = p.parse_args()
    assert a.frame_ms > 0
    report = analyze(a.frame_ms)
    a.output.write_bytes((json.dumps(report, indent=2) + '\n').encode())
    print(json.dumps(report, indent=2))
