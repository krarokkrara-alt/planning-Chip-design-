# PUK ECU Simulator

ชุดงานวิเคราะห์และแผนพัฒนาเครื่องจำลองสัญญาณ ECU ของ P.U.K Car Service

## อ่านและดูวิดีโอ

- [สรุปการตัดสินใจและแผนทดสอบ](Simulator-Decision.md) · [บันทึกการอภิปราย 5 ชั่วโมง](Debate-Log.md)
- [แผนผังระบบ](PUK-Simulator-Architecture.png)
- [วิดีโอพรีเซนต์พากย์ไทย 5:18](PUK-Simulator-Presentation-Thai.mp4) · [ฉบับสั้น 0:56](PUK-Simulator-Presentation.mp4)
- [บทพากย์และลำดับภาพ 11 ฉาก](video-scenes.json)

## เอกสารและผลทดสอบ

- [ทีม NVIDIA](NVIDIA.md) · [บทโต้แย้ง NVIDIA](Debate-NVIDIA.md)
- [ทีม FPGA/ASIC](Custom-Chip.md) · [บทโต้แย้ง FPGA/ASIC](Debate-FPGA.md)
- [CPU oracle](NVIDIA.CpuBenchmark.md) · [Waveform oracle](NVIDIA.WaveformBenchmark.md) · [Template sweep CPU/OpenCL](NVIDIA.TemplateSweep.md)

สคริปต์ PowerShell ในโฟลเดอร์นี้ใช้รันตัวตรวจรูปคลื่น ตัวอย่างสัญญาคิว และ benchmark ซ้ำ ผล GPU มาจาก OpenCL บน GTX 1070 Ti ด้วยข้อมูลสังเคราะห์ ส่วนผลวัดจากขั้ว ECU จริงเป็นงานขั้นถัดไป

สคริปต์ผลิตวิดีโอและบทเก็บไว้สำหรับแก้คลิป สคริปต์พากย์ใช้ `edge-tts` และสคริปต์ประกอบใช้ `imageio-ffmpeg` ติดตั้งลง `.puk-video-deps` จากนั้นรัน `.puk-narrate.py`, `.puk-storyboard.ps1` และ `.puk-mix.py` ตามลำดับ

