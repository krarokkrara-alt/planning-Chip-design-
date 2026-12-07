import json
import math
import subprocess
import wave
from pathlib import Path

root = Path(__file__).resolve().parent
work = root / ".puk-voice-work"
scenes = json.loads((root / "video-scenes.json").read_text(encoding="utf-8-sig"))
ffmpeg = next((root / ".puk-video-deps" / "imageio_ffmpeg" / "binaries").glob("*.exe"))
rate = 48000
fps = 24
samples_per_frame = rate // fps
opening = 12
ending = 29

def run(*args):
    subprocess.run([str(ffmpeg), "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)

def normalize(tempo):
    frames = []
    for i in range(1, len(scenes) + 1):
        target = work / f"pcm-{i:02d}.wav"
        run("-i", str(work / f"voice-{i:02d}.mp3"),
            "-af", f"atempo={tempo},highpass=f=65,loudnorm=I=-17:TP=-2:LRA=7",
            "-ar", str(rate), "-ac", "1", "-c:a", "pcm_s16le", str(target))
        with wave.open(str(target)) as audio:
            frames.append(audio.getnframes())
    return frames

voice_samples = normalize(0.91)
if sum(voice_samples) / rate + len(scenes) * (opening + ending) / fps < 305:
    voice_samples = normalize(0.88)

sequence = ["ffconcat version 1.0"]
total_video_frames = 0
last_name = None
with wave.open(str(work / "narration.wav"), "wb") as mix:
    mix.setparams((1, 2, rate, 0, "NONE", "not compressed"))
    for index, sample_count in enumerate(voice_samples, 1):
        voice_frames = math.ceil(sample_count / samples_per_frame)
        scene_frames = opening + voice_frames + ending
        cue_lengths = [opening + round(voice_frames * 0.32), round(voice_frames * 0.33)]
        cue_lengths.append(scene_frames - sum(cue_lengths))
        for beat, count in enumerate(cue_lengths):
            last_name = f"shot-{index:02d}-{beat}.png"
            sequence.extend([f"file '{last_name}'", f"duration {count / fps:.9f}"])
        mix.writeframes(b"\0\0" * (opening * samples_per_frame))
        with wave.open(str(work / f"pcm-{index:02d}.wav")) as clip:
            mix.writeframes(clip.readframes(sample_count))
        mix.writeframes(b"\0\0" * ((scene_frames-opening) * samples_per_frame-sample_count))
        total_video_frames += scene_frames
        print(f"Scene {index:02d}: {sample_count / rate:.2f}s voiced, {scene_frames / fps:.2f}s total")
sequence.append(f"file '{last_name}'")
(work / "shots.ffconcat").write_text("\n".join(sequence) + "\n", encoding="ascii")
duration = total_video_frames / fps
if duration < 300:
    raise ValueError(f"Video too short ({duration:.2f}s)")
out = root / "PUK-Simulator-Presentation-Thai.mp4"
run("-f", "concat", "-safe", "1", "-i", str(work / "shots.ffconcat"),
    "-i", str(work / "narration.wav"), "-map", "0:v:0", "-map", "1:a:0",
    "-t", f"{duration:.6f}", "-vf", "fps=24,format=yuv420p",
    "-c:v", "libx264", "-preset", "veryfast", "-crf", "19", "-threads", "4",
    "-c:a", "aac", "-b:a", "128k", "-metadata:s:a:0", "language=tha",
    "-movflags", "+faststart", str(out))
run("-i", str(out), "-map", "0:v:0", "-map", "0:a:0", "-f", "null", "-")
for i, offset in enumerate((5, 70, 106, 224, 290), 1):
    run("-ss", str(offset), "-i", str(out), "-frames:v", "1",
        str(work / f"verify-{i}.png"))
print(f"Verified picture and audio decode: {duration:.2f}s, {out.stat().st_size} bytes")
