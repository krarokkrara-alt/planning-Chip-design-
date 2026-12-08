# PUK Signal Fabric — โครงสร้างชิปต้นแบบ

> เอกสารแนวคิดสำหรับสร้างตัวจำลองสัญญาณ ECU แบบตั้งโต๊ะ อ้างอิงโจทย์และบทเรียนจาก [planning-Chip-design-](https://github.com/krarokkrara-alt/planning-Chip-design-/tree/main/PUK-ECU-Simulator) โดยออกแบบใหม่ตามงานของ PUK ไม่ใช่การทำซ้ำสถาปัตยกรรมหรือผลิตภัณฑ์ NVIDIA

## เป้าหมาย

สร้างแกนประมวลผลสัญญาณแบบกำหนดเวลาได้แน่นอนสำหรับ CKP/CMP, IGT/IGF และสัญญาณเซนเซอร์ โดยให้ฮาร์ดแวร์ใกล้ขา I/O รับผิดชอบขอบสัญญาณเรียลไทม์ ส่วน GPU/CPU ของคอมพิวเตอร์ใช้เตรียมชุดทดสอบ วิเคราะห์ trace และรันหลายกรณีพร้อมกัน การออกแบบนี้เริ่มจาก FPGA หรือ MCU ที่มี timer/PIO/DMA ก่อนพิจารณา ASIC เมื่อมีหลักฐานด้านปริมาณผลิตและต้นทุน

## ผังบล็อก

```mermaid
flowchart LR
  HOST[PC: โปรไฟล์และวิเคราะห์] -->|USB / Ethernet: คำสั่งและ event buffer| CFG[Command + DMA]
  CFG --> RAM[Profile RAM / Event Queue]
  RAM --> SCHED[Timebase + Event Scheduler]
  SCHED --> CKP[CKP Pattern Unit]
  SCHED --> CMP[CMP Phase Unit]
  SCHED --> IGN[IGT Capture / IGF Response]
  SCHED --> ANA[Sensor Waveform Unit]
  CKP --> SAFE[Output Safety + Level Interface]
  CMP --> SAFE
  IGN --> SAFE
  ANA --> SAFE
  SAFE --> ECU[ECU connector]
  ECU --> CAP[Input Capture + Timestamp FIFO]
  CAP --> DMA
  SAFE --> MON[Watchdog + Fault Monitor]
  MON --> SAFE
```

## บล็อกหลัก

| บล็อก | หน้าที่ |
|---|---|
| Timebase | ตัวนับอิสระความละเอียดสูงเป็นฐานเวลาเดียวสำหรับทุกช่อง; รองรับการเริ่มพร้อมกันและตั้งเฟส |
| Event Scheduler | อ่าน event ที่เตรียมไว้ล่วงหน้าจาก FIFO/DMA แล้วตั้ง compare; ไม่ต้องรอ CPU/host ต่อขอบแต่ละครั้ง |
| CKP Pattern Unit | สร้าง pattern ตามจำนวนฟันและช่องว่าง เช่น 60−2 หรือ pattern ที่กำหนด; ตำแหน่งฟันหายเป็นข้อมูลของ profile |
| CMP Phase Unit | สร้าง CMP โดยล็อกกับตำแหน่ง/มุมเครื่องและ phase offset ที่กำหนด ไม่เดินจากตัวจับเวลาแยก |
| Input Capture | timestamp ขอบ IGT/IGF และขาอินพุตที่เลือก พร้อม channel ID และสถานะ overflow |
| Sensor Waveform Unit | สร้าง PWM หรือ stream ไปยัง DAC ภายนอกสำหรับ MAP/TPS/ECT/O₂; อนาล็อกจริงใช้ภาคขับ/กรองภายนอกที่ตรวจตามโหลด |
| Command + DMA | รับ profile, RPM ramp, fault event และ replay; ส่ง trace ที่จับได้กลับไปยัง host |
| Safety + Monitor | watchdog, reset state, output enable, limit/range check, overrun/underrun flag, emergency disable |
| Profile RAM | เก็บ event/lookup table ของรอบทดสอบเพื่อให้เล่นซ้ำได้โดยไม่พึ่ง latency ของ USB/OS/GPU |

## เส้นทางข้อมูล

1. Host สร้าง profile ที่ระบุแหล่งข้อมูล รุ่น, tooth count/gap, phase, polarity, หน่วย, RPM range และสถานะว่าเป็นข้อมูลสังเคราะห์หรือ trace ที่วัดจริง
2. Host ส่ง profile และชุด event เป็น buffer; อุปกรณ์ตรวจขนาด/ช่วงค่าและยืนยัน checksum ก่อนเปิดเอาต์พุต
3. Scheduler แปลง event เป็น deadline บน timebase กลาง; CKP/CMP และเอาต์พุตที่สัมพันธ์กันจึงใช้จุดอ้างอิงเวลาเดียว
4. Input Capture บันทึกขอบตอบกลับเป็น record `(timestamp, channel, level, flags)` ลง FIFO/DMA
5. Host รับ trace ไปเทียบกับ oracle และคำนวณ edge error, phase error, latency, lost/extra edges และ underrun

GPU เป็นตัวเลือกฝั่ง host สำหรับ batch simulation หรือวิเคราะห์ trace จำนวนมากเท่านั้น การคำนวณ event ที่กำหนดขอบถัดไปแบบเร่งด่วนไม่ควรอยู่บนเส้นทาง GPU-to-ECU

## แนวทางเวลาและข้อกำหนด

- ใช้ timebase เดียวที่ความละเอียดระดับไมโครวินาทีหรือละเอียดกว่าเป็นเป้าหมายเริ่มต้น; ค่าความละเอียดและ clock จริงต้องเลือกหลังล็อกบอร์ด/FPGA และช่วง RPM เป้าหมาย
- กำหนดทุกขอบด้วย absolute timestamp หรือ timer compare เพื่อไม่สะสม drift จากการบวกเวลาหลังเหตุการณ์ล่าช้า
- ตั้งเกณฑ์ jitter, edge error, phase error และ IGT→IGF latency จาก ECU/trace ที่ยืนยันได้ ห้ามใช้ค่าประมาณในเอกสารเป็นเกณฑ์ผ่านขั้นสุดท้าย
- ทดสอบการเร่ง/ลด RPM, ขอบพร้อมกัน, FIFO เต็ม/ว่าง, คำสั่ง host ขาดหาย และ reset ระหว่างส่งสัญญาณ
- ระบุขั้วสัญญาณ, ระดับแรงดัน, กระแส, isolation และ protection แยกตามขา; ห้ามต่อ logic pin เข้าขั้ว ECU โดยตรงจนกว่าจะตรวจสเปกวงจรอินเทอร์เฟซ
- จัดลำดับความสำคัญของ capture/output แบบ hardware; UI, logging และ network ทำงานนอกเส้นทางวิกฤตเวลา

## ขอบเขต MVP

**รุ่น 0 — FPGA/MCU proof of concept**

- สร้าง CKP 60−2 และ CMP ที่ตั้ง phase ได้บน timebase เดียว
- input capture อย่างน้อยหนึ่งช่อง และ output อย่างน้อยสองช่อง พร้อม timestamp trace
- replay event buffer จาก host ผ่าน USB; ใช้ profile สังเคราะห์ที่มี seed และบันทึก metadata
- มี watchdog, output disable เมื่อผิดพลาด, ตัวบ่งชี้ overflow/underrun และ loopback test point
- ทำ comparator firmware บน MCU hardware timer/PIO เพื่อวัดว่า FPGA จำเป็นหรือไม่

**รุ่น 1 — ขยายช่องสัญญาณ** เพิ่ม IGT/IGF, sensor PWM/DAC และหลาย profile หลังยืนยัน timing กับอุปกรณ์วัดจริง

**ASIC** เป็นระยะหลัง เมื่อ FPGA proof ผ่านแล้ว, interface และจำนวนช่องคงที่, มี volume/cost target, power/thermal budget และ test/packaging plan ชัดเจน ก่อนหน้านั้น ASIC เพิ่มต้นทุนและลดความยืดหยุ่นเกินความจำเป็น

## สมมติฐานและข้อมูลที่ต้องยืนยัน

- เอกสารอ้างอิงเสนอให้แยกงานสร้างขอบเรียลไทม์ออกจากงาน GPU batch; ยังไม่มีข้อกำหนดผลิตภัณฑ์ที่ล็อกจำนวนช่อง, RPM สูงสุด, jitter limit หรือแรงดันของทุก ECU
- 60−2 เป็น profile ตัวอย่าง ไม่ได้หมายความว่า ECU เป้าหมายทุกตัวใช้ pattern นี้
- ต้องได้ firmware/connector pinout และ waveform capture ของ ECU เป้าหมาย พร้อม sampling rate, calibration และ revision ที่ตรวจสอบย้อนกลับได้
- ต้องกำหนดว่าอุปกรณ์เป็น ECU simulator หรือ ECU tester สำหรับแต่ละ I/O profile เนื่องจากทิศทาง IGT/IGF สลับกันได้ตาม setup

## ความเสี่ยงและการตรวจสอบ

| ความเสี่ยง | วิธีลด/ตรวจ |
|---|---|
| ตัดสินใจเลือก FPGA/ASIC ก่อนรู้โหลดจริง | เทียบ MCU hardware timer/PIO กับ FPGA บน replay ชุดเดียวกันและ workload เดียวกัน |
| สัญญาณ logic ถูกต้องแต่เสียรูปที่ขั้วต่อ | วัดที่ connector ภายใต้โหลดจริง; ตรวจ driver, isolation, pull-up, RC และสาย |
| profile สังเคราะห์ไม่แทน ECU เป้าหมาย | เก็บ trace จริงพร้อมแหล่งที่มาและ revision; แยกผลจริงกับผลจำลอง |
| buffer หมดหรือ scheduler พลาด deadline | ทำ stress test, บันทึกทุก overrun/underrun และกำหนด safe disable |
| การเร่ง GPU ดูเร็วแต่ระบบรวมช้า | วัดตั้งแต่ส่งข้อมูล host จนรับผลกลับ รวม transfer, queue และ I/O |
| interface ไฟฟ้าอาจทำให้อุปกรณ์เสียหาย | ออกแบบ protection ตามสเปก ECU และทดสอบ loopback/โหลดจำลองก่อนต่อ ECU |

**เกณฑ์ผ่านเบื้องต้น:** เล่นซ้ำ deterministic, ไม่มี edge หาย/เกินในชุด replay, phase และ latency อยู่ใน tolerance ที่ผู้ใช้กำหนดจากหลักฐานจริง, และเมื่อ fault เกิดเอาต์พุตเข้าสู่ safe state พร้อมมี trace ระบุสาเหตุ

