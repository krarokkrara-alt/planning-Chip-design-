# PUK Signal Fabric — ASIC Deep Dive

ชุดแบบร่างสำหรับพัฒนาตัวจำลองสัญญาณ ECU จากแนวคิดสู่สถาปัตยกรรม SoC และการผลิต wafer

## Files

- `CHIP_ARCHITECTURE.md` — ภาพรวมบล็อกสัญญาณและ MVP
- `DEEP_CHIP_DESIGN.md` — transistor, RTL/microarchitecture, timing, I/O, physical design, sign-off และ EUV lithography
- `AGENTS.md` — บทบาทและ handoff สำหรับทีมงาน
- `THAI_NARRATION.md` — บทพูดเต็มของคลิป
- `PUK-Signal-Fabric-Deep-Dive-Thai.mp4` — คลิปภาษาไทย 5:45 นาที, 1280×720

## RTL prototype

- [`rtl/puk_event_guard.sv`](rtl/puk_event_guard.sv) — FPGA proof-of-concept output guard
- [`rtl/README.md`](rtl/README.md) — event contract, integration requirements, and validation status

## Scope

เอกสารนี้เป็น design blueprint เท่านั้น ยังไม่มี RTL ที่ผ่าน synthesis, GDSII, silicon หรือ tapeout กับ TSMC ขั้นตอน EUV อธิบายการพิมพ์ pattern ลง wafer ทีละชั้น ไม่ใช่การประกอบชิปทั้งก้อนในเครื่องเดียว

ค่า timing และจำนวนช่องในเอกสารยังเป็นสมมติฐาน ต้องยืนยันด้วย ECU เป้าหมาย, pinout และ waveform ที่วัดจริงก่อนเริ่มออกแบบ/ต่อฮาร์ดแวร์

## References

- [TSMC Dedicated Foundry](https://www.tsmc.com/english/dedicatedFoundry)
- [ASML: EUV systems](https://www.asml.com/en/products/euv-lithography-systems)
- [ASML: How microchips are made](https://www.asml.com/en/technology/all-about-microchips/how-microchips-are-made)
- [SKY130 PDK known issues](https://skywater-pdk.readthedocs.io/en/main/known_issues.html)

