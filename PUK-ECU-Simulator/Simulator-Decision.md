# ทางเลือกฮาร์ดแวร์สำหรับ PUK ECU Simulator

**ข้อเสนอเบื้องต้น** พัฒนา PUK Simulator ต่อบน MCU โดยใช้วงจรจับเวลาและสร้างพัลส์ของชิปสำหรับสัญญาณหน้าเครื่อง เก็บ CUDA เป็นตัวเลือกสำหรับประมวลผล trace หรือจำลองหลายกรณีแบบออฟไลน์ เปิดทาง FPGA เมื่องานจริงเกินขีดจำกัดของ MCU ที่ปรับปรุงแล้ว ส่วน ASIC ควรพิจารณาหลังพิสูจน์ต้นแบบและต้นทุนต่อหน่วย

## งานเดิมที่กู้กลับมาได้

| งาน | หลักฐานที่พบ | สถานะ |
| --- | --- | --- |
| PukSimulator UNO V6.3.2 / V6.5 | แชต “หน้าปลั๊กโปรแกรม Simulator” มีเฟิร์มแวร์ V6.3.2 ที่ผู้ใช้ส่งและตาราง V6.5 ที่ระบุ CKP 60−2, CMP, IGT เข้า, IGF ออก และ MAP/TPS/ECT/O₂ | เก็บเป็นคนละ revision เงื่อนไขและขาต่อของรุ่นหนึ่งใช้ยืนยันอีกรุ่นไม่ได้ |
| RP2040 CKP/CMP | แชต “Simulator CKP CMP” ระบุ ZIP MicroPico, CKP 60−2 และ CMP ตัวอย่างที่ 1,000 RPM | พบคำอธิบาย ZIP และการอ้างถึงไฟล์ ยังไม่มี trace ที่วัดจากบอร์ดให้เทียบ |
| Stand Alone OLED PRO v2 | ซอร์สบน GitHub มี IGT output, IGF input, OLED และ rotary encoder | ทดสอบคนละทิศทางกับ UNO V6.5 จึงต้องระบุบทบาทของ Simulator และ ECU ในแต่ละ scenario |
| ESP32 DAC / Standalone LCD | พบซอร์สของทั้งสองรุ่น มี CKP/CMP 36−1 แบบทั่วไปและ DAC สำหรับช่องแอนะล็อก | ซอร์สมีตัวอย่างสัญญาณ ข้อมูลรูปคลื่นจากขาจริงยังขาด |
| Mega 2560 / 3ZZ-FE | เอกสาร repo บันทึกการคอมไพล์ อัปโหลดและ Serial regression รวม STOP/timeout และ IGF ON/OFF | IGF เป็นพัลส์ตามรอบ เอกสารยังระบุว่าขาดรูปคลื่นที่วัดจริงและเฟส CAM ที่ยืนยันกับ ECU |
| Diesel ECU Simulator v11.0 / Mega 2560 | แชต “Diesel ECU Simulator Bug” มีเฟิร์มแวร์ที่ใช้ Timer1 ISR และ Web Serial dashboard | ปัญหา UI สั่งงานต้องตรวจคนละเส้นทางกับ timing ตัวสร้างฟันเก่ารวมฟันที่เว้นไว้ท้ายรอบ จึงต้องเก็บตำแหน่งฟันที่เว้นเป็นรายการเมื่อรองรับหลาย gap |
| Multi-brand CKP/CAM | แชต “CKP/CAM Simulator Fixes” มีสเก็ตช์ Mega ที่ผู้ใช้ส่งและอาการ CKP ไม่ออก รวมโปรไฟล์ทั่วไปหลายแบบ | ใช้ทำชุดทดสอบย้อนกลับได้ ต้องยืนยันรูปแบบและเฟสกับ ECU แต่ละรุ่นก่อนใช้เป็นโปรไฟล์เฉพาะรุ่น |
| แผนต่อยอด AI และอุตสาหกรรม | แชต “Project Simulator AI” ระบุแนวทางต่อยอดจาก ECU/sensor/signal simulation ไปสู่ automation และ AI | เป็นทิศทางโครงการ การตัดสิน GPU ต้องอาศัยจำนวน trace ขนาดข้อมูลและแบบจำลองที่เลือกจริง |
| PukSimulator Gasoline / Diesel Phase-INJ | แชต “PukSimulator UNO โค้ดและคำแนะนำ” และ “ตัวจำลองสัญญาณเครื่องยนต์” มีชื่อไฟล์ ZIP และโครงสร้าง Arduino + Chrome Web Serial | ประวัติระบุไฟล์ `PukSimulator_Gasoline.zip` และ `PukDieselStartSimulator_V1.2_AutoChrome_PhaseINJ.zip` ยังไม่ได้ไฟล์ ZIP เดิมมาทดสอบ |
| Toyota 2KD และ P.U.K CAN Simulator | แชต “จำลองระบบ ECU 2KD” มีโจทย์ Rail/APP/MAP/ECT/IAT และ CAN ขณะที่ “สร้างตัวจำลองระบบรถ” มีเป้าหมายขยายไปเครื่องยนต์สันดาป รถไฟฟ้า และหน้าปัด | เก็บเป็น requirement และโปรไฟล์รอการยืนยัน เก็บข้อมูล CAN เป็น trace ต่างหากโดยใช้เวลาอ้างอิงร่วมกับสัญญาณอื่น |

[ซอร์สและเอกสาร Simulator-Group](https://github.com/krarokkrara-alt/Simulator-Group) · [ผลทดสอบ Mega IGF](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Mega2560_3ZZ_Bench/docs/IGF-test.md)

## สิ่งที่การเปลี่ยนชิปจะไม่แก้เอง

- ใน UNO V6.3.2 ที่พบ CKP สลับขาด้วยซอฟต์แวร์ตามค่า RPM และไม่มีตัวนับฟันที่สร้างช่องว่าง 60−2 ส่วน CMP เดินแยกและการสร้าง IGF มีคำสั่งรอ 1 ms ใน loop ประเด็นเหล่านี้ตรวจจากซอร์สของ V6.3.2
- ESP32 DAC เรียกเว็บเซิร์ฟเวอร์ใน loop เดียวกับที่สร้าง CKP/CMP ส่วนรุ่น LCD อัปเดตจอ I²C ใน loop เดียวกัน หาก loop มาช้า โค้ดเดินขอบทีละขอบและยังเพิ่มเวลานัดจากกำหนดเดิม ขอบหลังความล่าช้าจึงอาจถี่ผิดจังหวะ ค่า jitter บนหน้าจอคำนวณจากเวลาในเฟิร์มแวร์ จึงต้องเทียบกับรูปคลื่นจริงที่ขา
- ที่ 8,000 RPM ล้อ 60 ช่องมีระยะระหว่างช่อง 125 µs ส่วน 36 ช่องมีระยะประมาณ 208.3 µs ใช้เป็นตัวอย่างคำนวณขนาดของปัญหา ต้องกำหนด RPM สูงสุดจากรุ่นและโปรไฟล์ที่เลือกทดสอบจริง

[ESP32 DAC](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/arduino/PUK_ESP32_DAC_Simulator/PUK_ESP32_DAC_Simulator.ino#L86) · [ESP32 Standalone LCD](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/arduino/PUK_ESP32_Standalone_LCD/PUK_ESP32_Standalone_LCD.ino#L125)

## แผนวัดผลร่วมกัน

1. **สร้างชุด replay ที่รู้ว่ามาจากไหน** เก็บไฟล์เดิมพร้อม revision หรือ checksum แล้วแปลงเป็นโปรไฟล์ที่ระบุจำนวนฟัน ช่องฟันที่เว้น เฟส CMP ทิศทางและ polarity ของ IGT/IGF หน่วยเวลา ช่วง RPM แหล่งที่มา และสถานะยืนยัน แยกโปรไฟล์สังเคราะห์ออกจาก trace ที่จับจากอุปกรณ์จริง ใช้ลำดับเหตุการณ์ที่ตั้งอยู่บน timebase เดียวกัน
2. **ให้ CPU เป็นผลอ้างอิง** ตรวจจำนวนขอบต่อรอบ ตำแหน่ง gap เฟส CKP/CMP และผลเมื่อหยุดหรือขาดคำสั่ง ทดสอบทั้ง RPM คงที่ การเร่ง/ลดรอบ การเปลี่ยนค่าเร็ว ๆ เหตุการณ์พร้อมกัน และการรบกวนจากหน้าจอหรือการสื่อสาร
3. **วัด MCU จากขาจริง** เปรียบเทียบรุ่นปัจจุบันกับรุ่นที่แยก timing ออกไปใช้ hardware timer, input capture หรือ PIO วัดจำนวนขอบตก/เกิน ค่า phase error, pulse width, jitter p99 และค่าสูงสุด, IGT→IGF เมื่อโปรไฟล์กำหนด และเวลา STOP ใช้ logic analyzer หรือ oscilloscope และบันทึกรุ่นบอร์ด/เฟิร์มแวร์ เริ่มจากโต๊ะทดสอบอิสระก่อนเชื่อมกล่อง ECU
4. **วัด CUDA ด้วยภาระงานออฟไลน์จริง** เทียบ CPU แบบหลายเธรดกับ CUDA ที่วางข้อมูลซ้ำใน GPU memory ทดสอบ batch 1/16/256/4096 เป็นจุดสำรวจ วัดเวลาอ่านและแปลงไฟล์ ส่งข้อมูลไป GPU ประมวลผล ดึงผลกลับ และเขียนผล รวมทั้ง throughput และเวลา end-to-end จุดคุ้มทุนขึ้นกับจำนวนกรณีและปริมาณข้อมูลที่ต้องย้าย
5. **เปิดงาน FPGA เมื่อมีข้อจำกัดที่ระบุได้** ใช้ชุด replay เดียวกัน หาก hardware timer/PIO ยังพลาด deadline เมื่อหลายช่องทำงานพร้อมกัน ให้ย้ายเฉพาะวงจรตั้งเวลาและจับสัญญาณขึ้น FPGA เทียบรูปคลื่นจริงที่ภาค I/O เดียวกัน บันทึกต้นทุนบอร์ดและเวลาพัฒนา ใช้กรณี FPGA ชนะที่วัดได้เป็นฐานศึกษาความคุ้มค่าของ ASIC

[ATmega328/P Timer/Counter1](https://www.microchip.com/content/dam/mchp/documents/MCU08/ProductDocuments/DataSheets/ATmega48A-PA-88A-PA-168A-PA-328-P-DS-DS40002061B.pdf#page=121) · [CUDA Best Practices](https://docs.nvidia.com/cuda/cuda-c-best-practices-guide/index.html#data-transfer-between-host-and-device) · [กรณี HIL แบบ FPGA ของ MicroNova](https://www.ni.com/en/solutions/transportation/case-studies/micronova-uses-labview-fpga-for-exact-and-comprehensive-engine-simulation.html)

## ข้อโต้แย้งระหว่างสองทีม

| ประเด็น | ข้อโต้แย้ง | หลักฐานที่ใช้ชี้ขาด |
| --- | --- | --- |
| MCU หรือ FPGA สำหรับจังหวะสัญญาณ | ทีม NVIDIA ขอเทียบกับ MCU ที่ใช้ timer และ peripheral จริงก่อน ทีมชิปชี้ว่าเมื่อจำนวนช่องโตขึ้น PIO/DMA อาจติดจำนวน state machine, ช่อง DMA หรือ FIFO | ทำแผนจัดสรรทรัพยากรและทดสอบขณะช่องเข้าออกทำงานพร้อมกัน วัดที่ขา MCU และหลังวงจรแปลงสัญญาณ หากผิดหลังวงจรแปลงให้ตรวจวงจรส่วนนั้น |
| GPU จะคุ้มเมื่อใด | ทีม NVIDIA เสนอ CUDA เมื่อ replay เดิมต้องกวาดหลาย RPM/phase/fault พร้อมกัน ทีมชิปท้วงว่า I/O และคิวอาจลบข้อได้เปรียบ และควรวัดใกล้จุดตัดจริง | วัดเทียบ CPU ด้วยข้อมูลเดียวกัน หาก GPU มี overhead คงที่เพิ่ม `F` และลดเวลาต่อกรณีจาก `c` เป็น `g` แบบประมาณเชิงเส้น จุดตัดอยู่ที่ `B > F/(c−g)` เมื่อ `c > g` ยืนยันด้วยเวลารวมที่วัดจริง |
| ออกแบบบอร์ดหรือผลิตชิป | ทำ PCB ของ PUK ที่ใช้ MCU สำเร็จรูปได้เมื่อวงจร I/O และสเปกสัญญาณผ่านการทดสอบ งาน FPGA ออกแบบวงจรดิจิทัลบนชิปที่โปรแกรมได้ ส่วน ASIC มีค่าออกแบบ ตรวจสอบและผลิตเฉพาะอีกชุด | ASIC ต้องมี workload ที่นิ่ง ต้นแบบ FPGA ที่ผ่านการวัด การประเมินพื้นที่/พลังงาน/ความเร็วหลังวางวงจร ต้นทุนตรวจสอบและแก้แบบ ราคาจากผู้ผลิต และยอดผลิตที่ทำให้คืนทุนได้ |

**ชิ้นแรกที่ควรวัด** ใช้ Mega 2560 / 3ZZ-FE เป็นฐานเพราะมี Serial regression แล้ว เก็บ CKP/CMP และ STOP จากเครื่องมือวัดบนโต๊ะ ใช้ ESP32 DAC เป็นฐานเปรียบเทียบผลก่อนและหลังแยกงาน timing ออกจาก Web UI ถ้าต้องเทียบ MCU รุ่นอื่น ให้ใช้ replay และภาคแปลงสัญญาณเดียวกัน โปรไฟล์ตัวอย่าง 36−1, 36−2 และ 60−2 ควรอยู่คนละไฟล์พร้อมที่มา

เริ่มจากค่าที่ตรวจสอบจากซอร์ส Mega ได้ ที่ 800 RPM โค้ดตั้ง Timer1 ทุกประมาณ 1.042 ms ต่อครึ่งช่อง ผลที่คาดคือ CKP 34 ขอบขาขึ้นต่อรอบ รอบละประมาณ 75 ms และ gap ระหว่างขอบขาขึ้นประมาณ 6.25 ms ตรวจ CMP ต่อ 720° ด้วยเฟสทดสอบจากคำสั่ง CAM แล้วเพิ่มการเปลี่ยน RPM ขณะรันและ STOP/START ติดกันเพื่อจับความคลาดเคลื่อนบริเวณรอยต่อ ค่าเหล่านี้เป็นผลที่คาดจากเฟิร์มแวร์และนาฬิกาที่ระบุ การใช้กับ ECU ต้องยืนยันโปรไฟล์และวัดสัญญาณแยกต่างหาก [ซอร์ส Mega 2560](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Mega2560_3ZZ_Bench/firmware/Mega1ZZBench/Mega1ZZBench.ino#L41)

ใช้ ESP32 RMT เป็นตัวเลือกสร้างลำดับพัลส์และ MCPWM capture สำหรับบันทึกเวลาของขอบขาเข้า โดยตรวจทรัพยากรและความสามารถในการซิงก์บนชิปรุ่นที่มีอยู่จริง ถ้าต้องใช้ RP2040 PIO ให้รวมขนาด FIFO และเวลาที่ DMA เติมข้อมูลกลับในการวัดด้วย [RMT ของ ESP32](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/peripherals/rmt.html) · [MCPWM capture ของ ESP32](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/peripherals/mcpwm.html) · [RP2040 datasheet](https://datasheets.raspberrypi.com/rp2040/rp2040-datasheet.pdf)

[ข้อเสนอทีม NVIDIA](NVIDIA.md) · [ข้อเสนอทีมออกแบบชิป](Custom-Chip.md)
