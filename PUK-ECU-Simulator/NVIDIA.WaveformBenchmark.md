# Waveform oracle และผลถอดข้อมูลบน CPU

`./NVIDIA.WaveformOracle.ps1 -Repetitions 31` ผ่านกรณี pulse width ผิดแม้เวลาแต่ละขอบอยู่ใน tolerance, polarity ผิด, ลำดับข้ามช่องผิด, ลำดับสลับได้เมื่ออยู่ใน near-tie window, ขอบที่ตกบน tick เดียวกัน, epoch/หน่วยเวลาผิด และ trace ที่จบโดย pulse ยังไม่ปิด ชุดนี้เพิ่มจาก benchmark ขอบขึ้นอย่างเดียวใน `NVIDIA.CpuBenchmark.md` และใช้ waveform สังเคราะห์สองช่องสำหรับตรวจวิธีเทียบ

## วิธีเทียบและผลการวัด

ทั้งสองไฟล์มี `PUK2`, clock ID, source label, epoch, จำนวน ns ต่อ tick และจำนวนขอบตามด้วย record ที่เรียงตามเวลา แต่ละ record มี tick, channel และ polarity รูปแบบ binary ใช้ 10 bytes ต่อขอบในไฟล์ทดลองนี้ ส่วนรูปแบบ CSV ใช้ตัวเลข ASCII/UTF-8 โดยทั้งสองแบบแปลงเป็นโครงสร้างในหน่วยความจำเท่ากัน การ benchmark วัด CPU decode จาก byte arrays ใน RAM รวมการสร้าง array ปลายทาง ช่วงจับเวลาไม่รวมการเปรียบเทียบ waveform, disk, encode และการโอนไป accelerator ข้อมูลแต่ละชุดวัด 31 รอบหลัง warmup 4 รอบ

| ขอบ | CSV bytes | Binary bytes | CSV median / p95 (ms) | Binary median / p95 (ms) |
|---:|---:|---:|---:|---:|
| 512 | 4,730 | 5,179 | 0.067 / 0.139 | 0.016 / 0.028 |
| 16,384 | 175,836 | 163,899 | 1.771 / 3.707 | 0.373 / 0.606 |
| 262,144 | 3,101,341 | 2,621,499 | 21.552 / 38.067 | 6.388 / 10.118 |

ตัวอย่างใหญ่สุด decode binary เร็วประมาณ **3.37 เท่า** และลดเวลาที่วัดได้ **15.16 ms** เทียบ CSV ในชุดนี้ กรณีเล็กสุดใช้ bytes มากขึ้น แต่ยัง decode เร็วขึ้น ตัวเลขรวม allocation ที่ต่างกันของสอง decoder และ CSV ทดลองไม่มีการ quote ฟิลด์ metadata ที่มี comma รูปแบบสำหรับใช้งานจริงต้องรองรับจำนวนช่องมากกว่าสองช่อง พร้อม capture ID หรือ hash, profile/firmware revision, probe point, tick width, capture boundary, initial line state และสถานะ overflow/truncate เพิ่ม เก็บต้นฉบับเดิมควบคู่ สคริปต์นี้จับ pulse ที่ไม่ปิด แต่ยังไม่มี exporter flag และไม่ใช้กับ trace ที่เริ่มกลางพัลส์จนกว่าจะระบุสถานะขาเริ่มต้นได้

ตัวเปรียบเทียบตรวจ clock/epoch/หน่วยก่อนจับคู่ขอบต่อช่อง จึงยอมให้ลำดับ serialization สลับกันเมื่อเวลาที่บันทึกตรงกัน และยอมรับการสลับภายใน tolerance ที่ระบุสำหรับ expected cross-channel order ขอบที่มี signed time difference เป็นข้อกำหนดด้านความปลอดภัยของวงจรต้องกำหนด minimum separation และนโยบายให้ชัดแยกจาก tie serialization เสมอ

## คำตอบต่อทีม FPGA และผลต่อ GPU

ทีม FPGA เสนอ header เก็บ metadata ต่อ trace และ record 16 bytes `{tick:u64, epoch:u32, channel:u16, edge:u8, flags:u8}` สำหรับอุปกรณ์ การ benchmark ข้างบนวัดไฟล์ทดลอง packed 10 bytes โดยเก็บ epoch ทั้ง trace ใน header การเทียบ accelerator ใช้ metadata และขอบชุดเดียวกัน พร้อมนับค่า pack เป็นอุปกรณ์และส่งกลับผลจริง สถานะ `width`, `polarity`, `cross-channel order`, `timebase` และ `truncated capture` ต้องมีความหมายเดียวกันในคู่เทียบ อย่าใช้การเรียง channel ID ของ serializer เป็นหลักฐานว่าขอบที่ timestamp เท่ากันมีลำดับจริง

**เมื่อเปลี่ยน parser แล้ว GPU ต้องแข่งกับ CPU ที่อ่าน binary ได้เร็วขึ้น** ชุดนี้ชี้ว่าสามารถลดค่า decode ด้วยการเปลี่ยนรูปแบบไฟล์ก่อนเข้าถึง CUDA แต่ยังไม่มีเวลารวมจาก binary decode จนได้ verdict เพื่อคำนวณจุดคุ้มทุนใหม่ งานตรวจขอบอย่างเดียวอาจคงบน CPU ได้ดี ส่วน CUDA ยังมีโอกาสในส่วนที่คำนวณกับขอบเดิมซ้ำหลายครั้ง เช่น วิเคราะห์ waveform หลายช่องหรือกวาดสถานการณ์จำนวนมากบน trace ชุดเดียว เมื่อเก็บข้อมูลใน VRAM ได้ ให้วัดเส้นทาง raw CSV ถึงผล เทียบเส้นทาง binary ถึงผล และเส้นทางจากข้อมูล decoded อยู่แล้ว โดยรวมการโอนไปกลับและตรวจ verdict กับ CPU oracle
