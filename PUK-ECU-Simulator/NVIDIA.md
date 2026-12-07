# ข้อเสนอทีม NVIDIA สำหรับ PukSimulator

**ใช้ฮาร์ดแวร์จับเวลาใน MCU สำหรับขาสัญญาณ ECU และทดสอบ CUDA เป็นตัวเร่งงานบนคอมพิวเตอร์** เริ่มจากวัด PukSimulator เดิมก่อนเปลี่ยนชิป ผลตรวจซอร์สชี้จุดแก้ที่เฉพาะเจาะจงได้แล้ว ส่วนผลวัดสัญญาณและความเร็ว CUDA ยังต้องเก็บจากต้นแบบ

## หลักฐานจากงานเดิม

- `PUK_StandAlone_OLED_PRO_v2` ใช้ Arduino UNO/Nano สร้าง IGT ด้วย `micros()` และ `digitalWrite()` ใน loop เดียวกับ `display.display()` ซึ่งอัปเดต OLED ผ่าน I²C ทุกอย่างน้อย 100 ms หาก loop ตรวจเจอขอบช้า โค้ดจะตั้งจุดเริ่มเฟสเป็นเวลาปัจจุบัน ความล่าช้าจึงมีโอกาสสะสม วัดขอบจริงที่ปลั๊ก ECU พร้อมทำเครื่องหมายเวลาที่จออัปเดตก่อนระบุขนาดของปัญหา [IGT generator](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2.ino#L269-L287) [loop และ OLED](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2.ino#L419-L491)
- ที่ 7,000 RPM และ 8 pulses/rev คาบ IGT ตามสูตรในซอร์สคือประมาณ 1,071 µs ตั้ง duty 5% จะได้ high ประมาณ 54 µs ก่อนใช้ค่า clamp ที่ 100 µs ผลตามโค้ดจึงอยู่แถว 9% แม้ตัด jitter ออก ส่วน IGF ที่คาด 8 ขอบต่อ IGT จะมีระยะเฉลี่ยประมาณ 134 µs หากมาตามจังหวะสม่ำเสมอ ซึ่งต่ำกว่าเกณฑ์กรองขอบ 250 µs ต้องยืนยันความหมายของ ratio และช่วงที่ ECU รองรับก่อนนำค่านี้ไปเป็นเกณฑ์ FPGA หรือ CUDA [การตั้งค่าและตัวกรอง IGF](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2.ino#L48-L164) [สูตร IGT และ IGF](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2/PUK_StandAlone_OLED_PRO_v2.ino#L269-L315)
- แชต `Simulator CKP CMP` ระบุไฟล์ MicroPico สำหรับ RP2040, CKP 60-2 ที่ 1,000 RPM, และ CMP ตัวอย่าง ต้นแบบ 60 ช่องมีเวลา 1 ms ต่อช่องที่ 1,000 RPM ส่วน 10,000 RPM ให้ 100 µs ต่อช่องและใช้เป็นตัวอย่าง stress test ได้เมื่ออยู่ในขอบเขต ECU เป้าหมาย ให้เก็บรูปคลื่นจริงก่อนใช้ CMP เป็นข้อมูลอ้างอิง [Simulator CKP CMP](https://chatgpt.com/c/6a718863-c4fc-83ec-b6ff-34b2074d8d47)
- แชต `ออกแบบ Stand Alone Simulator` ระบุแนวทาง ESP32 สำหรับ Wi‑Fi ควบคู่ OLED และ repo ที่พบมีซอร์ส Arduino UNO/Nano สำหรับ Stand Alone รุ่นที่ตรวจแล้ว แยกต้นแบบที่มีซอร์สออกจากแนวทางที่บันทึกในแชตเมื่อเลือกไฟล์สำหรับเทียบ [ออกแบบ Stand Alone Simulator](https://chatgpt.com/c/6998a947-adc4-839d-b52c-2bd2530e469b) [Simulator-Group](https://github.com/krarokkrara-alt/Simulator-Group)
- เครื่องที่ตรวจด้วย `nvidia-smi` มี GeForce GTX 1070 Ti, VRAM 8192 MiB, ไดรเวอร์ 581.80 และค้นหา `nvcc` ผ่าน PATH ไม่พบ NVIDIA จัด 1070 Ti เป็น compute capability 6.1 จึงต้องใช้ CUDA Toolkit 12.9 หรือต่ำกว่าถ้าจะคอมไพล์ตรงให้ `sm_61` ใช้เครื่องนี้พิสูจน์ว่ารันได้ แล้วค่อยวัดบน GPU เป้าหมายเพื่อประเมินต้นทุน [รุ่น GPU และ compute capability](https://developer.nvidia.com/cuda/gpus/legacy) [ขอบเขตการคอมไพล์ CUDA 13.0](https://developer.nvidia.com/blog/whats-new-and-important-in-cuda-toolkit-13-0)

## โต้ข้อเสนอ FPGA และ ASIC

**FPGA รุ่นทดลองมีเหตุผลถ้า MCU ที่ใช้ฮาร์ดแวร์จับเวลาแล้วตกเกณฑ์จริง** การเทียบกับซอร์ส UNO ที่สลับขาจาก loop อย่างเดียวจะทำให้ผลเปรียบเทียบเอนเอียง ลอง hardware timer/input capture หรือ RP2040 PIO/DMA ภายใต้งาน OLED, Wi‑Fi, logging และคำสั่งเปลี่ยน RPM พร้อมกัน แล้ววัดจากจุดอ้างอิงเดียวกัน หากพลาดขอบหลังผ่าน logic pin ให้แยกผลของ optocoupler, RC, pull-up และโหลดสายก่อนตัดสินใจเรื่อง FPGA ทำ loopback บนโต๊ะก่อนวัดที่ ECU และใช้ภาครับส่งสัญญาณตามสเปก ECU [RP2040 PIO](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html#hardware_pio) [ESP32-S3 RMT](https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-reference/peripherals/rmt.html) [ผัง I/O เดิม](https://github.com/krarokkrara-alt/Simulator-Group/blob/main/Arduino_IDE/PUK_StandAlone_OLED_PRO_v2/WIRING.md)

**ทางเลือก GPU อยู่ที่จำนวนกรณีทดสอบและความหนักของโมเดล** ให้ MCU เล่นสัญญาณและ timestamp ที่ขาจริง คอมพิวเตอร์ทำการวิเคราะห์หลาย trace หรือคำนวณโปรไฟล์ RPM/phase/fault/โมเดลเซนเซอร์เป็น batch แล้วส่งตารางเหตุการณ์ล่วงหน้า กรณีที่ ECU ตอบแล้วต้องคำนวณขอบถัดไปในเวลาจำกัด ให้วางตรรกะนั้นใกล้ขาสัญญาณเสมอ ต้องวัดเวลาตั้งแต่รับข้อมูลจนพร้อมส่งผลและนับ buffer underrun ทุกครั้ง CUDA kernel time เพียงค่าเดียวใช้ตัดสินไม่ได้ [การลดเวลาโอนข้อมูลใน CUDA](https://docs.nvidia.com/cuda/cuda-c-best-practices-guide/index.html#data-transfer-between-host-and-device) [Nsight Systems](https://docs.nvidia.com/nsight-systems/UserGuide/)

**การกู้ข้อมูลเดิมเริ่มที่ระดับไฟล์และรูปแบบข้อมูล** ใช้ parser ฝั่งคอมพิวเตอร์ดึงโปรไฟล์จากซอร์ส, ค่า calibration, การตั้งค่า และไฟล์ scope ที่ระบุแหล่งได้ เก็บไฟล์ต้นฉบับควบคู่กับ timebase, รุ่น ECU, ระดับสัญญาณ, pin map และเวอร์ชัน firmware ทดสอบ CUDA หลังแยกว่าคอขวดอยู่ที่คำนวณหรืออ่าน/แปลงข้อมูล GPUDirect Storage เป็นทางเลือกเฉพาะระบบที่รองรับและมีงานโอนขนาดใหญ่บน critical path [GPUDirect Storage Design Guide](https://docs.nvidia.com/gpudirect-storage/design-guide/index.html)

## ตารางทดสอบที่ทั้งสองทีมใช้ร่วมกัน

| งานที่ใช้ข้อมูลเดียวกัน | ขนาดทดสอบ | ตัวชี้วัดที่จะตัดสิน |
|---|---|---|
| CKP 60-2 และ CMP replay จากโปรไฟล์อ้างอิง | 1 ECU จากรอบต่ำถึงสูง พร้อมเปลี่ยน RPM | ความคลาดเคลื่อนของขอบ/เฟสสูงสุด, p99.9, ขอบหาย, sync loss, เวลาตอบ Start/Stop |
| IGT OUT และ IGF IN ใน loopback | 1 ECU จำลอง ใช้ค่าต่ำ/กลาง/สูงและพัลส์รบกวน พร้อมเปิดจอและบันทึก | duty error ที่ปลั๊ก, การจำแนก OK/MISS/LOW/HIGH/NOISE, ขอบกรองผิด, deadline misses |
| สร้าง trace และ sweep RPM/phase/fault | 1, 16, 256, 4096 โปรไฟล์ เป็นจุดเริ่มทดลอง | CPU ที่ปรับแล้วเทียบ CUDA ด้วยเวลารวม, กรณีต่อวินาที, หน่วยความจำ, joules ต่อกรณี |
| วิเคราะห์ oscilloscope trace เดิม | 1, 16, 256, 4096 trace หรือจำกัดด้วยข้อมูลจริง | วัด cold/warm cache แยกกัน เก็บ parse, transfer, compute, output และเปรียบเทียบผลกับ CPU |

ให้ CPU สร้าง expected event timeline ที่กำหนด tick และกฎปัดเศษชัดเจน เปรียบเทียบรูปแบบขอบและจำนวนเหตุการณ์ตรงกันทุกกรณี ส่วนค่าวิเคราะห์แบบ floating point ให้กำหนด tolerance ก่อนจับเวลา วัด latency ที่ pin ด้วยอุปกรณ์เดียวกัน รายงานค่าสูงสุดคู่กับเปอร์เซ็นไทล์และจำนวนครั้งที่เกิน deadline [การควบคุม determinism ใน CUDA reductions](https://developer.nvidia.com/blog/?p=113316)

## จุดคุ้มทุนที่ตรวจได้จากผลวัด

ให้ `B` เป็นจำนวนกรณีต่อ batch, `F` เป็น overhead ที่เพิ่มขึ้นต่อ batch ของ CUDA เมื่อเทียบ CPU, `c` เป็นเวลาต่อกรณีของ CPU และ `g` เป็นเวลาต่อกรณีของ CUDA ที่รวมการโอนข้อมูลและการทำผลลัพธ์ให้พร้อมใช้งานแล้ว ภายใต้แบบจำลองเส้นตรงในช่วงที่วัด ถ้า `c > g` จุดที่ CUDA เริ่มชนะคือ `B > F / (c - g)` ถ้า `c ≤ g` และ `F ≥ 0` การเพิ่ม batch จะไม่ทำให้ชนะในช่วงนั้น วัดหลายขนาดเพื่อเห็นจุดหักเมื่อเต็ม VRAM หรือเกิด I/O contention และประเมิน latency แยกสำหรับ batch 1

สำหรับ ASIC ใช้ `V > (NRE_ASIC - NRE_baseline) / (C_baseline - C_ASIC)` เมื่อชิปมีต้นทุนต่อเครื่องต่ำกว่า baseline และส่วนต่างคงที่พอใช้ประมาณได้ ให้ `C` รวมบอร์ด วงจรสัญญาณ การทดสอบ และต้นทุนเครื่องเสียต่อหน่วย ส่วน `NRE` รวมออกแบบ verification ต้นแบบ mask/packaging setup และค่าเผื่อ respin เทียบกับตัวเลือกที่ผ่านสเปกในราคาที่ขอใบเสนอได้ ผล timing ใน RTL ใช้ตรวจสมมติฐานและเตรียมต้นแบบ แต่ผลตัดสินต้องรวม interface ที่ติดตั้งจริง

ข้อเสนอทีม NVIDIA คือยืนยัน MCU ที่ใช้ฮาร์ดแวร์จับเวลาบนโต๊ะทดสอบก่อน และเก็บเส้น CPU/CUDA จากชุดกรณีเดิมเพื่อหาว่างาน batch คุ้มที่ขนาดไหน ถ้า MCU ที่ปรับแล้วตกสเปกและต้นเหตุมาจากการประมวลผล ให้ย้ายเฉพาะ timing/loop ที่ตกเกณฑ์ไป FPGA หาก CUDA มีประโยชน์ในงาน batch ให้พัฒนาเป็นเครื่องมือคู่กับตัว Stand Alone

## ประเด็นที่ยังต้องตัดสินด้วยการทดสอบ

ทั้งสองทีมเห็นตรงกันว่าให้วัด ESP32 ด้วย peripherals ที่รองรับงานจริง ตามด้วย RP2040 PIO/DMA เมื่อจำเป็น แล้วพิจารณา FPGA หลังตรวจซ้ำด้วยภาคสัญญาณเดิม ประเด็นที่ยังเปิดคือจะลงทุนแรงพัฒนาเครื่องมือ CUDA หรือคง CPU สำหรับงานบนคอมพิวเตอร์ และความต้องการระบบในอนาคตบังคับให้ ECU ตอบกลับทันทีในลักษณะที่ MCU ทำไม่ทันหรือไม่

- **ขอบเขต FPGA** ทีม NVIDIA เสนอให้ยืนยันก่อนว่าความช้าอยู่ในวงจรตอบกลับที่เพิ่มทรัพยากรได้ เช่น การจับและสร้างขอบพร้อมกันหลายช่อง ถ้าเหตุอยู่ที่ analog settling หรือการเดินทางไปกลับผ่านคอมพิวเตอร์ ให้เปลี่ยนภาคสัญญาณหรือย้ายการตัดสินใจเข้า MCU แล้ววัดซ้ำ การวัด FPGA ใช้ภาคสัญญาณ จุดจับเวลา และ workload เดียวกันกับ MCU พร้อมทดสอบ buffer underflow และโหมดเมื่อคอมพิวเตอร์หลุด
- **เกณฑ์พัก CUDA** ใช้ CPU ต่อเมื่อกรณีจริงมี batch ต่ำกว่าจุดคุ้มทุน, I/O/parse อยู่บน critical path, ความถูกต้องตกเมื่อใช้ precision ที่เร็วขึ้น, หรือผลประหยัดเวลารวมและค่าไฟไม่คุ้มต้นทุนพัฒนา/ดูแล ในกรณี GPU 1070 Ti ให้แยกผลเทคนิคของการ์ดจากการประเมินต้นทุนเครื่องมือบน GPU เป้าหมาย
- **เกณฑ์ขยาย CUDA** ใช้ CPU oracle และเปรียบเทียบแบบจับคู่บน trace จริง ถ้า CUDA ผ่าน tolerance และเร็วกว่า CPU อย่างต่อเนื่องที่ batch ซึ่งเกิดจริง รวมการเตรียมข้อมูล/โอน/คืนผล แล้ววัดต้นทุนต่อกรณีเพื่อพิจารณานำไปใช้กับ regression, การวิเคราะห์ trace หรือสร้าง scenario ล่วงหน้า ถ้าต้องคำนวณโมเดลระหว่าง HIL ให้แสดง buffer horizon และเวลาส่งผลแย่สุดภายใต้ I/O และ UI load ก่อนขยายขอบเขต ส่วนงานที่บังคับตอบแบบ batch 1 ให้ทดสอบเป็นเกณฑ์แยกจาก throughput
- **เงื่อนไขที่ทีม NVIDIA จะสนับสนุน FPGA** MCU ที่ใช้ hardware timing ตก deadline หรือขาดช่องรับส่งจากการทดสอบซ้ำ และ FPGA ผ่านเกณฑ์เดียวกันพร้อมรับมือ underflow โดยมีเหตุผลด้านต้นทุนต่อเครื่องและภาระดูแล ส่วน ASIC จะเข้ารอบหลังงานเฉพาะทางและข้อกำหนดคงที่และยอดผลิตผ่านจุดคุ้มทุนจากใบเสนอราคา
