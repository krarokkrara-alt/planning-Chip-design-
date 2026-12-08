# PUK Signal Fabric — แบบออกแบบชิปฉบับลงลึก

**Revision:** 0.2 · **สถานะ:** ข้อเสนอเชิงสถาปัตยกรรมและแผน RTL-to-GDS · **ยังไม่ใช่ netlist หรือ layout สำหรับผลิต

เอกสารนี้ขยายแนวคิดเดิมจากผังบล็อก ไปถึงขอบเขตวงจรดิจิทัล ภาค I/O, physical design และขั้นตอน sign-off โดยใช้ PUK ECU Simulator เป็นโจทย์ตั้งต้น ชื่อ **PUK Signal Fabric** เป็นชื่อโครงการชั่วคราว

## 1. “ระดับ TSMC” หมายถึงงานหลายชั้น

TSMC เป็นบริษัท foundry ที่ผลิตวงจรรวมตามแบบของลูกค้า และมี ecosystem รวม process technology, PDK, IP, EDA qualification และ design flows ไม่ใช่ชื่อสถาปัตยกรรมชิปแบบเดียว [TSMC อธิบายโมเดล dedicated foundry](https://www.tsmc.com/english/dedicatedFoundry) และ [Open Innovation Platform](https://www.tsmc.com/english/dedicatedFoundry/oip) สำหรับงานระดับผลิตจริง ผู้ออกแบบต้องมี requirement, RTL, PDK และ IP ที่ตรงกับ process, ผ่าน physical verification และ sign-off ก่อนส่ง GDSII/OASIS ไปผลิต

ดังนั้น “ลงลึกระดับเดียวกับงานที่ส่ง foundry” ในเอกสารนี้หมายถึงวางสถาปัตยกรรมที่ตรวจต่อได้ตั้งแต่ requirement → RTL/microarchitecture → library/IP mapping → floorplan/clock/power/routing → DRC/LVS/STA/DFT → package/test plan ไม่ได้หมายความว่าเราเข้าถึง PDK ของ TSMC หรือใช้ node ของ TSMC แล้ว

## 2. Product definition ที่เสนอ

**หน้าที่หลัก:** สร้างขอบสัญญาณ CKP/CMP และเหตุการณ์ดิจิทัลตามเวลาที่กำหนด บันทึกอินพุต IGT/IGF ด้วย timestamp และเล่นชุดเหตุการณ์ซ้ำได้โดยไม่พึ่ง latency ของ host ระหว่างขอบ

**ขอบเขตภายใน ASIC:** timebase, event scheduler, pattern engines, capture timestamping, event/profile buffers, register/control plane, safety state machine และ test logic

**ขอบเขตภายนอก ASIC:** host MCU/USB/Ethernet bridge, protection/level drivers ที่ต้องรองรับแรงดันขั้ว ECU, isolation ตามการใช้งานจริง และ DAC/analog driver สำหรับ sensor waveform ในรุ่นแรก การแยกวงจรเหล่านี้ช่วยไม่ให้สมมติว่า core logic voltage สามารถขับขั้วรถยนต์ได้

### สมมติฐานตั้งต้นสำหรับทำต้นแบบ (ยังไม่ใช่สเปกผลิตภัณฑ์)

| หัวข้อ | ค่าตั้งต้นสำหรับวางบล็อก | ต้องยืนยันจากงานจริง |
|---|---|---|
| Digital outputs | 4 ช่องพร้อมตั้ง edge/event แยกกัน | จำนวนช่อง, polarity, push-pull/open-drain, simultaneous edges |
| Digital inputs | 8 ช่อง capture timestamp | จำนวน, threshold, hysteresis, filter และทิศทาง I/O |
| Timebase | reference clock 100 MHz; tick 10 ns | jitter ของ clock, tolerance, resolution ที่ waveform ต้องการ |
| Timestamp | counter 64-bit | ระยะเก็บ trace, wrap handling และ protocol |
| Pattern engines | CKP tooth/gap + CMP phase table | ECU/เครื่องยนต์, profile, phase reference, RPM/ramp limit |
| Host | SPI ไป host MCU, event buffer ล่วงหน้า | USB/Ethernet และ throughput ที่ต้องใช้ |
| SRAM | เริ่มประเมิน 64 KiB รวม profile/FIFO | ความยาว trace, burst, channel count และ area/power budget |
| Analog sensor outputs | external DAC/AFE เป็นรุ่นถัดไป | จำนวน DAC, resolution, sample rate, bandwidth, voltage/current |

ค่าในตารางเป็นเพียงค่าช่วยจัดโครงสร้าง ต้องล็อกใหม่เมื่อมี ECU รุ่นเป้าหมาย, pinout, trace, RPM สูงสุด และเกณฑ์ timing ที่วัดจากเครื่องมือจริง

## 3. ผัง SoC และขอบเขต clock domain

```mermaid
flowchart LR
  HOST[Host MCU / USB bridge] --> SPI[SPI + command parser]
  SPI --> CDC[Async command FIFO / CDC]
  CDC --> CTRL[Control + safety FSM]
  CTRL --> SRAM[Profile RAM + event ring buffer]
  SRAM --> SCHED[64-bit timebase + event scheduler]
  SCHED --> CKP[CKP tooth engine]
  SCHED --> CMP[CMP phase engine]
  SCHED --> OUT[Digital output compare bank]
  IN[ECU-side input pins] --> PAD[Input pads / protection]
  PAD --> SYNC[Synchronizer + optional filter]
  SYNC --> CAP[Capture timestamp + channel FIFO]
  CAP --> SRAM
  CKP --> PADOUT[Output pads]
  CMP --> PADOUT
  OUT --> PADOUT
  PADOUT --> AFE[External level driver / isolation]
  AFE --> ECU[ECU connector]
  DBG[JTAG / scan / MBIST] -. test .-> CTRL
```

ในรุ่นทดลอง แนะนำให้แยก host interface ออกจาก timing domain ด้วย asynchronous FIFO จุดข้าม clock domain ต้องมี synchronizer และ CDC review ระบุ latency ที่เกิดจากการซิงก์อินพุตไว้ในงบความคลาดเคลื่อน การส่งคำสั่ง USB/network และการวาด UI ห้ามอยู่บนเส้นทางสร้าง edge

## 4. จาก transistor ถึง logic cell

1. **ทรานซิสเตอร์:** cell logic สร้างจาก MOSFET ชนิด pMOS/nMOS ภายใต้กฎอุปกรณ์ของ process และแรงดันที่ PDK อนุญาต ในระดับ logic inverter ใช้เครือข่าย pMOS/nMOS ส่วน NAND/NOR และ flip-flop ใช้การจัดเครือข่าย transistor หลายตัว
2. **Standard-cell library:** RTL ไม่ได้แปลงเป็น transistor แบบอิสระทุกตัวระหว่าง synthesis แต่ map ไปยัง cell ที่ library และ PDK รองรับ เช่น inverter, NAND, mux, AOI, DFF, clock gate, tie, buffer และ isolation cell แต่ละ cell มี timing/power/area model ตาม PVT corner
3. **Memory macro:** SRAM ที่มีขนาดเหมาะสมควรใช้ compiler/macro จาก PDK หรือ IP ที่ได้รับอนุญาต ไม่ควรสมมติว่า 64 KiB SRAM จะกลายเป็น standard-cell flip-flop โดยไม่มีผลต่อ area/power
4. **Pad ring:** I/O pad, ESD network, power pad และ core logic เป็นคนละชั้นของวงจร ต้องเลือก pad library ตามแรงดันและข้อกำหนดไฟฟ้าของบอร์ด ภาค pad ของ ASIC ยังไม่ทดแทน level driver ที่ขั้ว ECU โดยอัตโนมัติ

การเลือก process node จึงต้องดู library, voltage domain, SRAM/IP, pad/ESD, yield, cost, packaging และเครื่องมือ sign-off ร่วมกัน ไม่สามารถเลือกจากเลข nanometer อย่างเดียว

## 5. RTL / microarchitecture ที่เสนอ

### `signal_fabric_top`

top-level port รวม `clk_ref`, reset, SPI, JTAG, digital input/output, interrupt/status และ test-enable เท่านั้น ห้ามให้ reset เป็น asynchronous release โดยตรงไปยังทุกบล็อก ให้ใช้ asynchronous assertion + synchronous deassertion แยกตาม clock domain และกำหนด reset value ของ output-enable เป็นปิด

### `timebase64`

- counter อิสระ 64-bit บน reference clock เป็นฐานเวลาร่วม; ตัด modulo หรือ reset counter ทุกครั้งที่ RPM เปลี่ยน
- compare ทุก edge ด้วย absolute deadline `(timestamp, channel, value, flags)` เพื่อไม่ให้เวลาคลาดสะสมตามขอบก่อนหน้า
- แยก prescaler/clock divider ออกจากแหล่งอ้างอิงหลัก หากต้องใช้ ให้บันทึกผล quantization ใน timing budget
- มี snapshot register ที่อ่านค่า 64-bit ได้อย่าง atomic จาก bus กว้างน้อยกว่า 64 บิต

### `event_scheduler`

- รับ event ที่ตรวจ range/checksum แล้ว เก็บใน ring buffer ที่มี read/write pointer และ sequence number
- รองรับ event timestamp เท่ากันหลายช่องและสั่ง toggle พร้อมกันใน cycle เดียว
- compare กับ timebase และ dispatch ไป channel engine; ระบุ latency สูงสุดจาก dequeue ถึง output register เป็นค่าที่พิสูจน์จาก STA/RTL
- เก็บ watermark, queue-full, queue-empty, late-event และ underrun flag แบบ sticky จน host acknowledge
- เมื่อ event มาช้าเกิน deadline ให้ใช้ policy ที่กำหนดชัด (drop/hold/safe-stop) และบันทึกเหตุผล ห้ามส่ง edge แบบ catch-up เป็น burst โดยไม่ได้ตั้งใจ

### `ckp_engine` และ `cmp_engine`

`ckp_engine` ถือ tooth index และ table ของ tooth period/gap ใช้ profile เช่น 60−2 เป็นข้อมูล ไม่ฝัง pattern เดียวใน logic `cmp_engine` รับ phase table ที่อ้าง tooth/timebase เดียวกัน เมื่อ RPM ramp เปลี่ยนให้ลงค่า period ชุดใหม่ที่ boundary ซึ่งกำหนดไว้ เพื่อตัด glitch กลาง pulse

ให้คำนวณ conversion RPM→period ใน host หรือ control plane ก่อนเริ่มรอบ และโหลด delta/deadline ที่ผ่าน range check แล้ว ตัว edge path ทำเพียง counter/compare/update ที่ deterministic ไม่ใช้ floating-point หรือ multiply หารหลาย cycle ในจังหวะสร้าง edge

### `capture_bank`

แต่ละอินพุตผ่าน pad/threshold ภายนอก, synchronizer 2-stage หรือ cell ที่เหมาะกับ PDK, optional digital filter และ edge detector จากนั้นบันทึก `{timestamp[63:0], channel_id, edge, flags}` เข้า FIFO การเพิ่ม filter ช่วยกัน glitch แต่เพิ่ม latency และอาจลบ pulse สั้น จึงต้องเปิด/ปิดได้ตามข้อกำหนดและวัด latency จริง

## 6. Event, memory และ software contract

เสนอ record ขนาด 16 bytes เพื่อจัดแนว bus: `timestamp[63:0]`, `channel[7:0]`, `value[1:0]`, `event_type[5:0]`, `sequence[15:0]`, `flags[15:0]`, `reserved[15:0]` (ต้องปรับ bit allocation และ endianness ให้ตรง host ABI) profile header ระบุ version, clock unit, channel map, polarity, tooth table, phase reference, source/hash, RPM range และ checksum

Firmware/host ต้องส่ง buffer ล่วงหน้าตาม watermark; DMA ลดการ copy แต่ต้องมี backpressure และจำนวน event สูงสุดต่อช่วงเวลา Event queue และ capture FIFO ใช้พื้นที่แยกกันเพื่อไม่ให้ trace input ที่เต็มไปบล็อกการสร้าง output ระบุ drop counter ต่อ FIFO และให้ safe-stop ทำงานโดย hardware เมื่อ underrun เกินนโยบาย

## 7. Clock, reset และ timing budget

ตัวอย่าง reference 100 MHz ให้หนึ่ง tick เท่ากับ 10 ns แต่ความเที่ยงตรงที่ connector ยังรวม clock source jitter, compare quantization, pad delay, external driver, isolation, cable, ECU load และ probe uncertainty จึงไม่เท่ากับ “ความแม่นยำ 10 ns” โดยอัตโนมัติ

สร้าง timing budget เป็นตารางราย path: `reference source → counter → comparator → output register → pad → driver → connector` และฝั่งรับ `connector → receiver → synchronizer → capture register` กำหนด worst-case, PVT, input setup/hold และ uncertainty จาก measurement setup เมื่อได้ trace จริง จึงตัดสินได้ว่าต้องเพิ่มความละเอียด clock, dedicated output cell หรือ timestamp interpolation หรือไม่

เปิด clock domain เท่าที่จำเป็น: `clk_ref` สำหรับ timebase/edge engine, `clk_host` สำหรับ SPI/command, และ `clk_test` หาก test interface ต้องแยก ทุก CDC crossing ใช้ async FIFO หรือ handshake ที่ตรวจได้ ห้ามส่ง multi-bit bus ข้ามโดเมนด้วย synchronizer แยกบิตโดยตรง

## 8. I/O และ mixed-signal boundary

- digital core ใช้ logic level ตาม library; pad ต้องตรงกับแรงดันบอร์ด และภายนอก ASIC ต้องมี driver ที่ออกแบบตาม electrical spec ของ ECU
- วาง fail-safe output enable ให้ปิดเมื่อ power-on, reset, watchdog, invalid profile, queue underrun และ brownout ที่ตรวจได้
- อย่าใส่ high-voltage automotive driver ลง ASIC รุ่นแรกโดยไม่จำเป็น; แยก protection, current limiting, isolation และ connector circuitry ไว้บน board เพื่อเปลี่ยนได้ระหว่าง validation
- waveform sensor แบบ analog ใช้ external DAC → reconstruction filter → buffer/driver → connector ใน MVP ระบุ resolution, sample rate, settling, noise และ load หลังรู้ sensor target
- ทดสอบ bench loopback และ dummy loads ก่อนเชื่อม ECU จริง วัดที่ connector ภายใต้สายและโหลดที่ระบุ

## 9. Physical design และ sign-off (RTL-to-GDS)

1. **Synthesis:** lint/elaborate RTL, constrain clocks/IO, synthesize, map เข้า standard-cell library และตรวจ equivalence หลัง optimization
2. **Floorplan:** กำหนด core/die, utilization, macro SRAM, pad ring, pin placement, keep-out, power domains และทางเดิน clock; วาง scheduler/engines ใกล้ output pads เพื่อลด critical path
3. **Power planning:** วาง rings/straps/mesh, power switch หากมีหลาย domain, well tap/endcap/decap; วิเคราะห์ static/dynamic IR drop และ electromigration ตาม current model
4. **Placement/CTS:** วาง standard cells, repair congestion/timing, สร้าง clock tree, balance skew/insertion delay และตรวจ reset/clock gating
5. **Routing:** global/detail route, parasitic extraction, antenna repair, metal fill และ post-route timing; แก้ max transition/cap/fanout และ hold paths
6. **Sign-off:** STA ทุก PVT corner/mode, DRC, LVS, ERC, antenna, density/fill, IR/EM, CDC/RDC, formal equivalence, DFT coverage และ package pin continuity
7. **Tapeout/manufacturing:** ส่ง database และ collateral ตาม format/PDK ที่ foundry รับรอง ทำ mask/wafer probe/package/ATE characterization; silicon bring-up เทียบ waveform ที่ pad และ board แล้วป้อนผลกลับสู่ ECO/revision ถัดไป

OpenROAD อธิบาย flow RTL-to-GDS ที่ครอบคลุม floorplan, placement, CTS และ routing [ดู flow documentation](https://openroad.readthedocs.io/) SKY130 เป็นทางเลือกสำหรับเรียนรู้/ทดสอบ flow บางประเภท แต่เอกสาร PDK ระบุชัดว่า release สาธารณะ **ไม่ได้ตั้งใจให้ใช้ผลิตใน production ขณะนี้** [SKY130 known issues](https://skywater-pdk.readthedocs.io/en/main/known_issues.html) จึงใช้แทน sign-off ของ foundry/PDK เชิงพาณิชย์ไม่ได้

## 10. จาก chip layout เข้าเครื่อง EUV

EUV เป็นขั้นตอน lithography บางส่วนในโรงงาน wafer fabrication ไม่ได้เอา die ที่ประกอบเสร็จแล้วเข้าเครื่องเพื่อสลัก transistor ทั้งหมดพร้อมกัน การออกแบบ layout ถูกแปลงเป็น reticle/mask สำหรับแต่ละชั้น กระบวนการสร้างชิปต้องวนซ้ำ deposition, coat resist, expose, develop, etch และ metrology หลายชั้น เครื่อง EUV ใช้กับชั้นที่ต้องการลวดลายละเอียดที่สุด ส่วนชั้นอื่นอาจใช้ DUV ตาม process integration [ASML อธิบายการผลิตชิปและบทบาทของ reticle](https://www.asml.com/en/technology/all-about-microchips/how-microchips-are-made)

```mermaid
flowchart LR
  LAYOUT[Mask data / OPC] --> RETICLE[Reflective reticle]
  TIN[Tin droplets + laser] --> SRC[13.5 nm EUV source]
  SRC --> MIRRORS[Collector + multilayer mirrors]
  RETICLE --> MIRRORS
  MIRRORS --> RESIST[Wafer coated with resist]
  RESIST --> DEVELOP[Expose / develop]
  DEVELOP --> ETCH[Etch pattern into target layer]
  ETCH --> INSPECT[Metrology / inspection]
  INSPECT --> NEXT[Next layer: repeat]
```

1. **เตรียม mask data:** OPC/ computational lithography ปรับ pattern ใน reticle เพื่อชดเชยผลทาง optical และ process ก่อน exposure
2. **สร้าง EUV:** ระบบ ASML ใช้ CO₂ laser ยิงหยดดีบุกเพื่อทำให้เป็น plasma และปล่อยแสง EUV ที่ความยาวคลื่น 13.5 nm กระบวนการแหล่งกำเนิดทำซ้ำได้ถึงประมาณ 50,000 ครั้งต่อวินาที [ASML: light source](https://www.asml.com/en/technology/lithography-principles/light-and-lasers)
3. **นำแสงไปยัง wafer:** EUV ถูกดูดกลืนโดยอากาศและวัสดุส่วนใหญ่ จึงต้องใช้ทางเดินแสงในสุญญากาศ ใช้ multilayer mirrors แทนเลนส์ และใช้ reflective reticle ซึ่งฉาย pattern ลง wafer โดยลดขนาด reticle 4 เท่าตามข้อมูลระบบ ASML [EUV system optics and vacuum](https://www.asml.com/en/products/euv-lithography-systems)
4. **พิมพ์ resist:** wafer ที่เคลือบ photoresist ถูกจัดตำแหน่งบน wafer stage ให้ตรงกับ reticle แสงทำให้ resist เปลี่ยนคุณสมบัติทางเคมี แล้วขั้น develop เปิด/ลบส่วนที่ต้องการตามชนิด resist
5. **ถ่ายโอนและตรวจลาย:** etch ถ่าย pattern ลงชั้นวัสดุด้านล่าง ตามด้วย metrology/inspection ก่อนขึ้นชั้นถัดไป ลาย transistor และลายโลหะเชื่อมต่อจึงเกิดจากหลายรอบการสร้างชั้น ไม่ใช่ exposure ครั้งเดียว

**สำหรับ PUK Signal Fabric:** EUV ไม่เปลี่ยน logic หรือจัดวาง timing engine ให้เรา หน้าที่ของเราในฐานะผู้ออกแบบคือส่ง design database ที่ผ่าน sign-off; foundry/กระบวนการผลิตนำ mask, lithography รวมถึงขั้นตอนวัสดุและ etch ไปสร้างชั้นจริงบน wafer รายละเอียด process window, resist, dose, OPC และ mask data เป็นข้อมูลเฉพาะของ foundry และลูกค้า

## 11. DFT, package และ bring-up

DFT ขั้นต่ำประกอบด้วย scan chain สำหรับ sequential logic, JTAG/TAP หรือ test access ที่กำหนดสิทธิ์ชัดเจน, MBIST สำหรับ SRAM, ID/revision register, safe test mode ที่ไม่ขับสัญญาณออกโดยไม่ตั้งใจ และ test point สำหรับ clock/reset/status การทดสอบ wafer/package ต้องแยก functional vectors, memory test, boundary/IO test และ analog test ของบอร์ด

เลือก package หลังนับจำนวน signal/power/ground/test pins, thermal, SI/PI, ESD, assembly availability และต้นทุน ตัวอย่าง QFN เป็นเพียงตัวเลือกสำหรับพิจารณา ยังระบุ package หรือ pin count ไม่ได้จนกว่าจะตรึง interface/board stack-up

## 12. แผนพัฒนาและเกณฑ์ผ่าน

| Stage | Deliverable | Gate เพื่อไปต่อ |
|---|---|---|
| A. Requirements | ECU/profile, pinout, traces, timing/electrical limits, test plan | requirement ทุกข้อมีที่มาและผู้ยืนยัน |
| B. Executable model | Python/C++ reference model สำหรับ event, CKP/CMP และ capture | deterministic replay พร้อม golden vectors |
| C. RTL FPGA prototype | RTL timebase/scheduler/channel/capture, assertions, FPGA board | jitter/latency/missed-edge ผ่านเกณฑ์ที่ผู้ใช้อนุมัติ และ safe-stop ผ่าน fault injection |
| D. ASIC feasibility | PPA estimate, SRAM/pad/IP choices, target foundry/PDK, cost/yield/package | area/power/cost มีตัวเลขจาก flow ไม่ใช่เดา |
| E. RTL-to-GDS | mapped netlist, floorplan, CTS, route, sign-off reports | DRC/LVS clean, STA/IR/EM/DFT sign-off ตาม process |
| F. Silicon validation | ATE results, bench waveforms, correlation vs model | silicon ผ่าน electrical/timing envelope ที่ล็อกไว้ |

**ข้อเสนอ:** ทำ FPGA/MCU proof ก่อนและเริ่ม PPA exploration บน mature/open flow เพื่อเรียนรู้เครื่องมือ จากนั้นเลือก foundry/node กับ partner เมื่อได้ requirement และ budget จริง ห้ามระบุ “ระดับ N3/N2 ของ TSMC” เป็นสเปกจนกว่าจะมี foundry access, qualified PDK/library/IP และ sign-off flow พร้อมกัน [TSMC annual report อธิบายบทบาท PDK, technology files และ design ecosystem](https://investor.tsmc.com/sites/ir/annual-report/2024/2024%20Annual%20Report.E.pdf#page=53)

## 13. ข้อมูลค้างที่ต้องตัดสินใจก่อนเริ่ม RTL จริง

1. ECU และรุ่นเครื่องยนต์แรกที่จะรองรับคืออะไร และอุปกรณ์อยู่ฝั่ง simulator หรือ tester?
2. ต้องสร้าง/จับช่องใดบ้าง จำนวนเท่าไร และสัญญาณใดต้องทำพร้อมกัน?
3. RPM ต่ำสุด/สูงสุด, tooth/gap, phase, pulse width, jitter, edge error และ latency ที่ยอมรับได้?
4. ระดับไฟฟ้า/กระแส/pull-up/isolated ground และ connector pinout ที่ยืนยันจากเอกสารหรือการวัด?
5. trace capture จริง, sampling/calibration และ fixture แบบใดจะใช้เป็น golden reference?
6. เป้าหมายเป็น prototype, lab instrument หรือผลิตเชิงพาณิชย์; งบ, ปริมาณ, package และข้อกำหนด automotive ใดใช้?

จนกว่าจะตอบคำถามเหล่านี้ได้ เอกสารนี้เป็น **design blueprint** ไม่ใช่ RTL ที่ผ่าน synthesis, GDS, silicon, ECU compatibility claim หรือ TSMC tapeout

