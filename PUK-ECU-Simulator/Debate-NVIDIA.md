# PukSimulator รอบสอง | ทีม NVIDIA

ข้อเสนอรอบนี้คือใช้ฮาร์ดแวร์จับเวลาของ MCU ทำ CKP/CMP และ IGT/IGF ที่ปลั๊ก ECU ส่วนคอมพิวเตอร์นำ trace เดิมมาทำ replay, ตรวจผลย้อนหลัง และรัน regression หลายกรณี ใช้ CUDA เมื่อวัดว่าลดเวลาหรือต้นทุนของงานคอมพิวเตอร์ได้จริง เปิดทาง FPGA หาก MCU ที่จัดสรร peripheral อย่างเหมาะสมพลาดข้อกำหนดที่ปลั๊ก และ FPGA แก้สาเหตุเดียวกันได้

## กรณีที่แข็งที่สุดของทีม FPGA

FPGA มีเหตุผลเมื่อแต่ละช่องต้องสร้างหรือจับขอบพร้อมกัน โปรไฟล์ต้องเปลี่ยนทันทีจากข้อมูลที่ ECU เพิ่งส่งกลับ และไม่มีเวลาเดินทางผ่าน host สมมติให้ PukSimulator รุ่นหนึ่งจำลองทั้ง CKP/CMP, จับ IGT/IGF หลายช่อง และสลับ fault ตามเงื่อนไขในวงรอบเดียว FPGA สามารถวางตัวจับเวลา ตัวตัดสินใจ และ state machine ที่เดินขนานกันได้ การเคลื่อนย้าย critical path ไป fabric จึงอาจลดการแข่งขันระหว่าง FIFO, DMA และ firmware interrupt ข้ออ้างนี้มีน้ำหนักมากขึ้นถ้า GPIO หรือ peripheral ของ MCU ไม่พอ หรือการจัดสรรซ้ำตอนเปลี่ยนโปรไฟล์ทำให้เกิดช่องว่างที่วัดได้

มุมที่ทีม NVIDIA ขอให้พิสูจน์คือเงื่อนไขข้างต้นเกิดใน PUK รุ่นไหน และขาดเป็นจำนวนเท่าไร จาก profile ที่เข้าถึงได้ งาน CKP/CMP รุ่นทดลองเป็นสองสัญญาณ ส่วน Stand Alone รุ่น UNO มี IGT OUT, IGF IN และ UI การที่ซอร์ส UNO ใช้ loop จับเวลาและส่ง OLED ในเส้นทางเดียวกันยังไม่บอกว่า timer compare, input capture, RMT หรือ PIO จะพลาดด้วย วัดทั้งก่อนและหลัง AFE เดิมและแก้คอขวดตามตำแหน่งที่เกิด หากขอบที่ logic pin มาตรงแต่ปลั๊กเลื่อน การเปลี่ยน fabric เพียงอย่างเดียวก็ยังไม่พิสูจน์ว่าจะแก้ waveform นั้น [เฟิร์มแวร์ PUK Stand Alone](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2.ino#L269-L287) [ภาค I/O เดิม](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/WIRING.md) [PIO ของ RP2040](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html#hardware_pio) [RMT ของ ESP32-S3](https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-reference/peripherals/rmt.html)

## กรอบโหลดที่ hardware ต้องรองรับ

| ตัวแปร | วิธีตั้งค่าหรือหาขอบเขต |
|---|---|
| จำนวนช่องและทิศทาง | ทำบัญชี CKP/CMP, IGT, IGF, sensor analog และ bus แยกขาเข้า/ออก ระบุช่องที่ต้องจอง timer/capture/PIO/RMT พร้อมกัน |
| อัตราขอบเฉลี่ยและขอบถี่สุด | ใช้ wheel pattern, รอบสูงสุด, duty เล็กสุด, phase และอัตรา slew ของ RPM นับขอบทั้งขึ้นและลงตามชนิดช่อง สำหรับ 60-2 ที่ 1,000 RPM slot = 1 ms แต่ช่วงขอบจริงอาจสั้นกว่านั้นตาม duty และการซ้อนช่อง |
| เวลาตอบกลับ | ข้อกำหนด `D` วัดจากขอบเข้า ณ จุดที่ ECU ส่งจนถึงขอบออกที่ ECU เห็น ไม่ใช้เวลาระหว่าง CKP slots เป็น `D` โดยอัตโนมัติ |
| ความคลาดเคลื่อนเวลา | ตกลง jitter ที่ยอมได้ต่อขอบ, phase error ตลอดรอบ, duty error, การหลุด sync และจำนวนขอบตกหล่นก่อนวัด |
| ขนาด burst และเวลาที่อ่าน FIFO ไม่ได้ | วัดทั้ง input capture และ output queue กำหนดจำนวนเหตุการณ์สูงสุดในช่วงที่ DMA/CPU/host หยุดให้บริการ จองพื้นที่เผื่อขอบที่มาตรงรอยต่อ buffer และทดสอบ overflow/underflow |
| ภาครับส่งสัญญาณ | วัด propagation, rise/fall, threshold, settle time และ skew ที่ logic pin และขั้วใต้โหลดเดียวกัน |

งบเวลาฝั่งบอร์ดวัด `Tsense + Tsync + Tqueue + Tlogic + Tdrive + Tsettle ≤ D` ใช้สัญญาณ GPIO marker ทำให้เห็นจุดรับ/ส่งแล้วจับด้วยออสซิลโลสโคปเครื่องเดียวกัน ใช้ phase ที่ทำให้ขอบ input มาพร้อมกัน รอบ ramp ที่ขอบ PWM แคบ และเปิด OLED/Wi‑Fi/USB telemetry ตามรุ่นจริง ทำซ้ำด้วยช่วงที่บล็อก DMA หรือใกล้เต็ม FIFO ตามกลไกจริงของบอร์ด รวม timeout, disconnect, sequence gap และการเปลี่ยนโปรไฟล์ตรงขอบ buffer รายงาน deadline misses, longest miss, max, p99.9 และจำนวนตัวอย่างแยกกัน p99.9 ตอบความถี่ของ tail ในชุดข้อมูลที่วัด ส่วนการอ้าง hard deadline ต้องมีขอบเขตจากแบบจำลองทรัพยากร/clock และพฤติกรรมเมื่อเกินขอบเขตด้วย

## Windows, PCIe และงาน HIL

ตรวจด้วย `nvidia-smi` ได้ GTX 1070 Ti, WDDM, PCIe Gen 3 x16 ณ เวลาที่เรียกคำสั่ง ค่าลิงก์บอกความกว้างและรุ่นของ PCIe ในขณะตรวจ ส่วนเวลา host→GPU→host รวมการรอ CPU, driver submission, GPU scheduling, copy, completion และอุปกรณ์ส่งข้อมูลเข้าบอร์ดอีกทอดหนึ่ง WDDM มี preemption และ TDR ซึ่งรองรับการฟื้นตัวของกราฟิก ตัวเลข timeout ของ TDR ไม่ใช่งบตอบ ECU การทดสอบบนเครื่องที่ว่างหรือวัด CUDA events ที่ kernel ให้ข้อมูลไม่พอสำหรับกำหนด hard deadline [WDDM GPU preemption](https://learn.microsoft.com/en-us/windows-hardware/drivers/display/gpu-preemption) [WDDM TDR](https://learn.microsoft.com/en-us/windows-hardware/drivers/display/timeout-detection-and-recovery) [NVIDIA Windows CUDA installation guide](https://docs.nvidia.com/cuda/archive/12.9.0/cuda-installation-guide-microsoft-windows/index.html)

ถ้าทีมต้องการใช้โมเดล GPU ขณะ HIL ให้กำหนดข้อตกลงสองระดับ

1. **ข้อมูลที่คำนวณล่วงหน้าได้** ส่ง event chunks ซึ่งมี `profile_id`, `epoch`, ลำดับ, tick เริ่มและจบ, checksum และ expiry ให้ MCU ตรวจแล้วเก็บล่วงหน้า ช่วงสำรอง `H` ต้องมากกว่าเวลาคอมพิวเตอร์หยุดให้บริการที่ยอมรับรวมเวลาขนส่งและเวลาตรวจข้อมูล ตั้ง watermark เพื่อให้ MCU สลับโหมดเมื่อเหลือ buffer ต่ำกว่าที่กำหนด
2. **เหตุการณ์ที่เปลี่ยนคำตอบทันที** MCU ประทับเวลาที่ขาเข้าแล้วใช้กฎในเครื่องเพื่อตัดสินว่าจะทำต่อหรือยกเลิก chunk ที่คำนวณไว้ ถ้าผลที่ถูกต้องต้องอาศัย input ใหม่และกำหนดตอบน้อยกว่าเวลาที่ระบบคอมพิวเตอร์รับประกัน ให้รันเงื่อนไขนั้นบน MCU/FPGA GPU ทำงานได้ในช่วงที่ผลชุดเดิมยังใช้ได้ และส่งกลับเฉพาะ chunk รุ่นใหม่ก่อน expiry ทดสอบการค้างของ host, packet สลับลำดับ, GPU reset, การเปลี่ยน epoch ตรงขอบ และชี้ชัดว่าปลั๊กจะคงสถานะที่ตกลงหรือหยุดตามข้อกำหนดอุปกรณ์

## ข้อมูลเดิมที่นำกลับมาใช้ได้

เก็บ trace scope และไฟล์โปรเจกต์ต้นฉบับตามที่หาได้จริง เก็บ manifest ระบุ repo commit หรือ hash, รุ่น ECU/เครื่องยนต์, tooth pattern, phase reference, logic polarity, sampling interval, channel mapping, calibration และตำแหน่ง probe ระบุสถานะข้อมูลให้ชัดว่าเป็น waveform วัดจริง ข้อมูลจากซอร์ส หรือ scenario ที่สร้างขึ้น อนุญาตให้ค่าไม่ทราบคงอยู่ และกัน trace ที่ไม่ทราบ timebase ออกจากชุดทดสอบ timing

แปลงเป็น event stream ที่ใช้ integer ticks และข้อกำหนด rounding คงที่ แยก waveform analog ที่ใช้ศึกษาขอบเสียออกจากรายการ transition สำหรับ replay ผูก derived trace เข้ากับ hash ต้นฉบับและเวอร์ชัน parser ใช้ CPU ทำ reference timeline และทดสอบตัวแปลงด้วย profile 60-2 ที่ทราบจำนวน slots, ขอบหาย, expected phase และจุดเริ่มนับ รอบเดิมกล่าวถึง CMP ตัวอย่าง จึงใช้เป็น regression ของตัวแปลงได้ ส่วน phase ของเครื่องยนต์จริงต้องมาจากหลักฐานเฉพาะรุ่น [Simulator CKP CMP](https://chatgpt.com/c/6a718863-c4fc-83ec-b6ff-34b2074d8d47)

## CUDA แบบ offline จะคุ้มเมื่อไร

งานที่มีโอกาสคุ้ม ได้แก่ การกวาดหลายค่าของ RPM/phase/noise/fault บน trace เดียวกัน การกรองหรือหาคุณลักษณะของ waveform หลายช่องหลายไฟล์ และประเมินโมเดลเซนเซอร์หลายชุดที่ใช้ input เดียวกัน คนละกรณีมี state แยกกันและสามารถเก็บ input หรือ state ใน VRAM ผ่านหลาย kernel ได้ เปรียบกับ CPU ที่ vectorize และใช้หลายเธรดตามเหมาะสม ถ้า workload คือเปิดไฟล์ไม่กี่ไฟล์ แปลง CSV หรือ replay event table ชุดเดียว ให้ CPU เป็นสมมติฐานต้นทาง [CUDA Best Practices Guide](https://docs.nvidia.com/cuda/cuda-c-best-practices-guide/index.html)

สำหรับการทดสอบครั้งแรก วัด batch 1/16/256/4096 ภายใต้เวลาจบรวมต่อ batch แยก ingest, parse, transfer, compute, output และค่าเริ่มระบบ วัดซ้ำโดยจับคู่ trace เดียวกันและรายงาน cold/warm แยกกัน ใช้ `F + B × g < B × c` เป็นสมการตั้งต้นเมื่อ `F` คือ overhead เพิ่มของ GPU ต่อ batch, `g` คือเวลาต่อกรณีของ GPU รวมค่าโอนและคืนผล และ `c` คือเวลาต่อกรณีของ CPU ถ้า `c > g` จะได้ `B > F/(c-g)` ภายในช่วงที่เวลาประมาณเชิงเส้น หลังเจอจุดที่ VRAM เต็มหรือความเร็ว disk เปลี่ยน ให้ใช้เส้นที่วัดจริงแทนสมการ

ประเมินต้นทุนด้วยปริมาณงานที่เกิดจริงต่อปี รวมค่าเครื่อง ค่าไฟ และเวลาพัฒนา/ดูแล ถ้า throughput ดีแต่ GPU ไม่มีงานป้อนบ่อยพอให้ใช้ CPU ต่อ ถ้า model ใช้เส้นทางควบคุมที่แยกกันมากหรือเพิ่ม precision แล้วเสียความเร็ว ให้เลือกจากผลรวมตามข้อกำหนดเดิม หาก trace ถูก parse และ preprocess โดย CPU เวลาส่วนนั้นยังอยู่ในการประเมิน ส่วน CUDA Graphs มีไว้ลด overhead การส่งงานซ้ำหลังพิสูจน์ว่า launch เป็นคอขวด [CUDA Graphs](https://docs.nvidia.com/dl-cuda-graph/latest/cuda-graph-basics/cuda-graph.html)

## จุดที่ทีม NVIDIA จะเปลี่ยนข้อเสนอ

- **เลือก FPGA ในผลิตภัณฑ์ตัวแรก** เมื่อ MCU hardware timing ที่เลือกตามรุ่นและผ่าน resource review พลาดข้อกำหนดจาก workload จริงซ้ำได้ อีกทางเลือก MCU ที่สมเหตุสมผลยังติดข้อจำกัดเดียวกัน และ FPGA ผ่านด้วย AFE, สาย, trace และภาระงานเดียวกัน ให้เก็บราคาบอร์ด, ค่า verification, เกณฑ์ yield และภาระ support ก่อนลงต้นทุน
- **คง CPU สำหรับงาน offline** เมื่อ correctness ไม่ผ่าน, จุดคุ้มทุนสูงกว่า batch จริง, เร่ง compute แล้ว latency รวมขยับน้อย หรือจำนวนงานจริงไม่คืนทุน
- **ลงทุน CUDA** เมื่อความถูกต้องผ่านและกรณีใช้งานส่วนใหญ่คุ้มจาก end-to-end benchmark ที่วัดซ้ำ พร้อมเก็บ CPU fallback เพื่อรองรับรุ่นฮาร์ดแวร์และวิเคราะห์ผลย้อนหลัง
- **ให้ ASIC เข้ารอบ** เมื่อข้อกำหนด I/O/อัลกอริทึมและรุ่น ECU เป้าหมายมีเสถียรภาพ ตรวจการผลิตและการทดสอบได้ และส่วนต่างต้นทุนต่อเครื่องของบอร์ด MCU/FPGA กับ ASIC คืน NRE ได้ในช่วงปริมาณขายที่ประเมินจากข้อมูลจริง ไม่เอา nominal CPU/GPU/FPGA throughput มาแปลงเป็นยอดขาย
