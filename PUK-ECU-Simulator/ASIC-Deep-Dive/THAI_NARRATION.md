# บทบรรยายคลิป PUK Signal Fabric ฉบับลงลึก

ความยาวคลิป 5:45 นาที • เสียงสังเคราะห์ภาษาไทย (เร่งความเร็ว 1.2×) • 15 ฉาก รวมขั้นตอนพิมพ์ลาย EUV ลงบน wafer

## ฉาก 01 — เริ่มจากโจทย์ ไม่ใช่ชื่อ process

คลิปนี้ลงลึก PUK Signal Fabric ตั้งแต่ทรานซิสเตอร์ไปจนถึงขั้นส่งแบบผลิต โดยยึดโจทย์สร้างและจับสัญญาณ ECU ก่อน คำว่า TSMC ใช้แทนโรงงานผลิต ไม่ใช่รูปแบบโครงสร้างชิป

## ฉาก 02 — Foundry กับ PDK

TSMC เป็น foundry รับแบบของลูกค้าไปผลิต ส่วน PDK กำหนดโมเดล transistor, cell library, timing, กฎวางโลหะ และไฟล์ตรวจ DRC กับ LVS แต่ละ process มีชุดของตัวเอง เราจึงออกแบบตามแนวทางนี้ได้ แต่ห้ามอ้างว่าใช้ node ของ TSMC หากไม่มีสิทธิ์และ PDK

## ฉาก 03 — จาก transistor เป็น logic

pMOS และ nMOS ทำหน้าที่เป็นสวิตช์ เมื่อจัดเป็น inverter หรือ NAND ก็ได้ประตูตรรกะพื้นฐาน จากนั้น library รวม logic เป็น standard cell เช่น flip-flop, mux และ buffer เครื่องมือ synthesis เลือก cell ตามเวลา พื้นที่ และพลังงาน ไม่ได้สุ่มวาด transistor

## ฉาก 04 — บล็อกหลักของ SoC

SoC แบ่งเป็น control plane กับ signal path host ส่ง profile ผ่าน SPI ไปยัง FIFO ส่วน control ตรวจ version, checksum และขอบเขตค่า ก่อนเตรียม event RAM ตัว timebase กับ channel engine เล่นงานต่อได้โดยไม่รอคอมพิวเตอร์หรือหน้าจอ

## ฉาก 05 — Timebase กลาง

เสนอ counter 64 บิตบน reference clock เดียว ตัวอย่างหนึ่งร้อยเมกะเฮิรตซ์ให้ tick สิบนาโนวินาที แต่ไม่ได้รับประกันขอบที่ขั้ว ECU แม่นสิบ nanosecond เพราะยังมี jitter ของ oscillator, delay ของ output pad, driver, สาย และโหลด

## ฉาก 06 — CKP และ CMP engine

CKP engine เก็บ tooth index และคาบของแต่ละฟัน ช่องว่างอย่าง 60 ลบ 2 อยู่ใน profile ไม่ฝังในวงจรถาวร ส่วน CMP engine ผูก phase กับ CKP เดียวกัน เมื่อเปลี่ยน RPM ให้ลงค่าใหม่ที่ขอบรอบ เพื่อลด glitch กลาง pulse

## ฉาก 07 — Event scheduler + RAM

event แต่ละรายการระบุ timestamp, channel และระดับขา scheduler ส่ง event ที่ถึงเวลาพร้อมกันใน cycle เดียว ใช้ absolute deadline ไม่บวกเวลาจาก edge ก่อนหน้า RAM และ FIFO แยกฝั่งส่งกับฝั่ง capture พร้อม watermark, overrun และ underrun flags

## ฉาก 08 — Input capture

อินพุตผ่าน receiver และ synchronizer ก่อน capture bank บันทึกเวลา 64 บิต, channel, ขอบขาขึ้นหรือลง และสถานะ overflow การซิงก์ลด metastability แต่เพิ่มความหน่วงกับความไม่แน่นอน จึงต้องวัดรวมใน timing budget

## ฉาก 09 — ขาออกและสัญญาณ analog

ขา logic ในชิปไม่ควรขับ connector ECU โดยตรง บอร์ดต้องกำหนดแรงดัน กระแส pull-up และการป้องกันตามคู่มือ ส่วน sensor analog เริ่มจาก DAC ภายนอก ผ่าน low-pass filter และ buffer แยกจาก digital core ก่อนกำหนด sample rate กับระดับไฟฟ้า

## ฉาก 10 — Clock, reset และ CDC

host interface อาจใช้ clock คนละชุดกับ signal engine ทุกจุดข้ามโดเมนใช้ asynchronous FIFO หรือ handshake reset ปิด output ทันทีเมื่อเริ่มทำงาน แต่ปล่อย reset แบบ synchronous ในแต่ละ domain แล้วตรวจ CDC และ reset-domain crossing

## ฉาก 11 — Floorplan และ power grid

physical design เริ่มจากกำหนด die กับ core วาง SRAM macro, pad ring และ power domain แล้วจัดเครื่องสร้างสัญญาณใกล้ขา output ออกแบบ power grid และ decap เพื่อจำกัดแรงดันตก วิเคราะห์ IR drop, กระแสในลายโลหะ และความร้อนตาม corner

## ฉาก 12 — Placement, CTS และ routing

หลังวางเซลล์ เครื่องมือทำ clock tree synthesis เพื่อคุม skew จากนั้น route และดึง parasitic ของเส้นจริงกลับมาคำนวณใหม่ แบบที่ผ่าน timing ก่อน route อาจตกหลัง route ต้องแก้ setup, hold, fanout, congestion และ transition จนปิด timing ได้

## ฉาก 13 — Verification และ DFT

ก่อนผลิตต้องจำลอง profile และ fault, ตรวจ formal equivalence, CDC และ STA ทุก PVT corner หลัง route ต้องผ่าน DRC, LVS, IR drop และ electromigration ใส่ scan chain, JTAG และ memory BIST เพื่อให้ทดสอบทุกชิปได้หลังผลิต

## ฉาก 14 — EUV พิมพ์ลวดลายทีละชั้น

หลัง sign-off โรงงานเตรียม reticle แล้วใช้ EUV พิมพ์ลายชั้นสำคัญบน wafer เคลือบ photoresist เลเซอร์ยิงหยดดีบุกให้เกิดพลาสมาและแสง 13.5 นาโนเมตร กระจกหลายชั้นสะท้อนแสงในสุญญากาศผ่าน reticle ลง resist แล้ว develop, etch และตรวจ ก่อนทำซ้ำในชั้นถัดไป EUV ไม่ได้ประกอบชิปทั้งก้อน

## ฉาก 15 — ทางไปสู่ silicon

ขั้นถัดไปคือเลือกรุ่น ECU เก็บ pinout กับ trace จริง และกำหนด tolerance จากเครื่องมือวัด ทำ reference model แล้วพิสูจน์บน MCU หรือ FPGA เมื่อจำนวนช่อง timing และงบชัด ค่อยทำ PPA กับ PDK ที่มีสิทธิ์ และส่งผลิตหลัง sign-off ครบ


