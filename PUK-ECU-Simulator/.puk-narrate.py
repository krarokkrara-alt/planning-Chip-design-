import asyncio
import json
import sys
from pathlib import Path

root = Path(__file__).resolve().parent
sys.path.insert(0, str(root / ".puk-video-deps"))
import edge_tts

work = root / ".puk-voice-work"
work.mkdir(exist_ok=True)
scenes = json.loads((root / "video-scenes.json").read_text(encoding="utf-8-sig"))

async def voice():
    for index, scene in enumerate(scenes, 1):
        path = work / f"voice-{index:02d}.mp3"
        if path.exists() and path.stat().st_size > 2000:
            continue
        temp = path.with_suffix(".part")
        await edge_tts.Communicate(
            scene["narration"], "th-TH-NiwatNeural", rate="-7%", pitch="-2Hz"
        ).save(str(temp))
        temp.replace(path)
        print(f"Voice {index}/{len(scenes)}: {path.stat().st_size} bytes", flush=True)

asyncio.run(voice())
