# การเทียบ template หลายกรณีบน trace เดิม

`./NVIDIA.TemplateSweep.ps1 -Repetitions 21` ทดสอบการอนุมาน phase จาก CKP สังเคราะห์ 60−2 จำนวน 32 รอบ, 16 samples ต่อ slot และ 30,720 ตัวอย่างต่อ template แทรก shift 23 samples และ noise แบบกำหนดผลซ้ำได้ แล้วค้นค่าสหสัมพันธ์สูงสุดจาก template 60−2 เดิม, ช่องฟันหายที่ย้ายตำแหน่ง และ template ที่มีฟันหายเพิ่ม CPU direct correlation กู้คืน template เดิมและ lag 23 ได้จาก 768 candidates ผลนี้ใช้กับการวิเคราะห์ offline เท่านั้น

| Templates × lags | จำนวนคูณและสะสม | ข้อมูลเข้าไม่ซ้ำ | ข้อมูลอ่านตามสูตร | ผลลัพธ์ | CPU median / p95 (ms) |
|---|---:|---:|---:|---:|---:|
| 1 × 1 | 30,720 | 122,880 B | 122,880 B | 8 B | 0.081 / 0.120 |
| 3 × 1 | 92,160 | 245,760 B | 368,640 B | 24 B | 0.317 / 0.402 |
| 1 × 32 | 983,040 | 122,942 B | 3,932,160 B | 256 B | 3.228 / 4.089 |
| 3 × 32 | 2,949,120 | 245,822 B | 11,796,480 B | 768 B | 9.896 / 15.718 |
| 1 × 256 | 7,864,320 | 123,390 B | 31,457,280 B | 2,048 B | 23.159 / 30.778 |
| 3 × 256 | 23,592,960 | 246,270 B | 94,371,840 B | 6,144 B | 65.768 / 68.122 |

จำนวนคูณและสะสมคือ `samples × lags × templates` ตัวอย่างทั้ง template และ waveform เป็น int16 ส่วนคะแนนเป็น int64 ปริมาณ logical reads นับ 4 bytes ต่อคูณและสะสมซึ่งไม่ใช่ DRAM หรือ PCIe traffic ที่วัดจริง จำนวน bytes ไม่ซ้ำคือ templates บวกช่วงตัวอย่างที่จำเป็นของ observed waveform ก่อนส่งผล ใช้ score ทุก candidate เพื่อให้ตรวจ parity ได้ ค่าเวลามาจาก CPU direct scalar แบบเธรดเดียวและไม่รวม decode, เตรียม template, disk หรือ GPU ไม่มีการวัด FFT, sparse-edge หรือ template แบบ normalize และค่า peak ใช้ยืนยันกรณีสังเคราะห์นี้เท่านั้น

## สิ่งที่เปลี่ยนจากการเช็กขอบทีละ trace

การตรวจ template เดียวใน lag เดียวมีเวลาวัดเพียง 0.081 ms บน CPU direct เมื่อกวาด 3 templates × 256 lags บน trace เดิม ข้อมูลเข้าไม่ซ้ำเพิ่มแค่ราว 2 เท่า แต่จำนวนคูณและสะสมเพิ่ม 768 เท่า งานลักษณะนี้เปิดโอกาสให้จัดเก็บข้อมูลไว้ใน VRAM แล้วกระจาย lag/template ข้ามหน่วยคำนวณ จุดท้าทาย GPU แบบตรงตัวต้องต่ำกว่า 65.768 ms สำหรับกรณีใหญ่ที่สุดบน CPU direct เพียงเพื่อชนะ baseline ที่วัด ส่วนเป้าหมาย 2 เท่าต้องต่ำกว่า 32.884 ms รวม upload, dispatch, คืนผล และเวลาที่ตกลงนับร่วมกัน ตัวเลขเหล่านี้เป็นเกณฑ์ทดลองจาก CPU direct และจะลดลงถ้า CPU แบบ SIMD, FFT หรือเทียบจาก sparse edges เร็วกว่า

## คำตอบต่อทีม FPGA

เวลาที่ปลั๊กและ analog path เป็นตัวตัดสินงาน HIL จริง ส่วน phase inference หรือการคัด fault templates ใน archive เป็นงานอีกชนิดที่ใช้ MAC และใช้ trace ซ้ำได้ จึงมีเหตุผลจะวัด GPU สำหรับงานนี้โดยไม่เปลี่ยน I/O engine กรณีที่ต้องทดสอบต่อเพื่อเลือก backend ได้แก่ RPM ramp, multi-gap, missing/extra edge และการเทียบ confidence ของคะแนนอันดับหนึ่งกับอันดับสอง ใช้ CPU direct เป็น oracle ของ candidate scores แล้วเทียบ CPU ที่ปรับแล้ว, FFT และ sparse matching ภายใต้เกณฑ์ระบุ phase/fault เดียวกัน CPU scalar baseline ในตารางยังไม่ตัดสินผู้ชนะ

สำหรับ true closed-loop เห็นด้วยให้ใช้ counterfactual A/B ที่ prefix เหมือนกันจน commit queue แล้วเปลี่ยน IGT จริงหนึ่งเหตุการณ์ภายใต้ host stall วัดว่า IGF ตอบแตกต่างภายในหน้าต่างที่ปลั๊กหรือไม่ วิธี offline ข้างบนไม่สามารถทดแทนการวัด causality นั้นได้

## ผลวัด OpenCL บน GTX 1070 Ti

รัน `./NVIDIA.OpenClSweep.ps1 -Repetitions 21` ผ่าน OpenCL 3.0 ที่ไดรเวอร์ NVIDIA 581.80 มีอยู่ใน Windows เครื่องงาน ตัวโปรแกรมใช้ OpenCL API และสร้าง kernel ด้วย OpenCL C 1.2 CPU scalar, SIMD 16 lanes และ parallel SIMD คำนวณ dot product int64 เดียวกับ GPU ซึ่งกระจายหนึ่ง candidate ต่อ workgroup ผลทุก score ตรงกันแบบ bit-for-bit ในทุกกรณี รวม 768 candidates ในแถวสุดท้าย

| Templates × lags | CPU direct แบบเร็วสุดที่วัดในรอบนี้ median / p95 (ms) | GPU ส่งข้อมูลใหม่และอ่านผล median / p95 (ms) | GPU เก็บ input ค้างใน VRAM + อ่านผล median / p95 (ms) |
|---|---:|---:|---:|
| 1 × 1 | 0.042 / 0.064 | 0.117 / 1.461 | 0.038 / 0.574 |
| 3 × 1 | 0.109 / 0.143 | 0.192 / 1.090 | 0.060 / 0.536 |
| 1 × 32 | 0.540 / 0.861 | 0.202 / 1.660 | 0.069 / 0.560 |
| 3 × 32 | 1.051 / 1.372 | 0.346 / 1.094 | 0.084 / 0.554 |
| 1 × 256 | 2.256 / 4.929 | 0.318 / 1.575 | 0.104 / 0.602 |
| 3 × 256 | 5.811 / 8.057 | 0.425 / 1.032 | 0.192 / 0.702 |

ชุดใหญ่สุดวัด median H2D 0.202 ms, enqueue + `clFinish` 0.206 ms และ D2H 0.018 ms เป็นเวลา wall clock ของขั้นตอนฝั่ง host ค่า median ของแต่ละขั้นจึงอาจบวกไม่ตรงกับ median ทั้งชุด ใช้ managed input ที่ไม่ได้ขอ pinned allocation โดยตรง และ blocking read/write กลับมาครบทุก score ไม่รวมไฟล์ ภาค I/O จริง หรือการเปลี่ยนรูปแบบ waveform หลังเริ่ม process รอบนี้ setup/context/queue ใช้ 919.613 ms และ program/build/kernel ใช้ 114.272 ms ซึ่งอาจได้ประโยชน์จาก cache ของไดรเวอร์ในเครื่อง ระยะแรกของชุดใหญ่ใช้ allocation 0.0130 ms และส่งข้อมูลจนคืนผลครั้งแรก 1.0104 ms

ถ้าใช้ median นี้ประมาณทั้ง session และต้องส่ง input ใหม่ทุกครั้ง ต้องรันงานหนักประมาณ **193 ครั้ง** ใน context เดิมก่อนคืนค่าเริ่มระบบเทียบ CPU parallel SIMD (`1,034.484 / (5.8113 − 0.4247)` ปัดขึ้น) การรันเพียงครั้งเดียวจึงเริ่มที่ CPU ได้เร็วกว่า แถว 1 × 32 ชนะ CPU ที่ median แต่ p95 ของ OpenCL full ยังยาวกว่าในการทดลองนี้ สำหรับชุดใหญ่ GPU ลดเวลาของ direct dot products ที่วัดได้ แต่ยังต้องเทียบ exact prefix/runs สำหรับ template สองระดับ รวมถึง FFT หรือ sparse เมื่อเหมาะกับข้อมูล

แยกค่า GPU สำหรับงาน offline บน workstation หรือเครื่องเช่าออกจาก BOM ของ PUK Stand Alone ตรวจจำนวน analysis ต่อวัน, P95 ของเวลารอคิว, สัดส่วนงานที่ reuse context/input และเวลาถ่ายข้อมูลก่อนตัดสินใจซื้อหรือเช่า พิจารณา GPU ในเครื่องผลิตภัณฑ์ก็ต่อเมื่อผู้ใช้ต้องทำ analysis หนักแบบ local ต่อเนื่องตามข้อกำหนด และการวัดบนเครื่องต้นแบบแสดงว่าชนะ CPU ที่ปรับแล้วในเวลารวม รวมค่าไฟ ความร้อน และข้อจำกัดการเชื่อมต่อที่ตกลงกัน

## รอบทดสอบร่วมกับวิธี prefix ของทีม FPGA

รุ่นสคริปต์ล่าสุดเพิ่ม prefix sum สำหรับ waveform สองระดับที่ซ้ำทุก 960 samples และกรณี multi-level ซึ่งความกว้างและแอมพลิจูดเปลี่ยนตามช่องฟันกับรอบ จึงไม่ซ้ำทุก revolution การวัด 31 รอบใน process เดียวใช้ข้อมูลเดียวกันสำหรับ CPU scalar, SIMD, parallel SIMD และ OpenCL วิธี prefix ทำงานกับรูปแบบซ้ำสองระดับ เทียบผล exact กับ CPU scalar ทุก score ตารางแสดงแถว 768 candidates ทั้งสองกรณี

| รูปแบบ 3 × 256 | CPU ที่เร็วสุดในการทดสอบ median / p95 (ms) | GPU ส่งข้อมูลใหม่และอ่านผล median / p95 (ms) | GPU เก็บ input + อ่านผล median / p95 (ms) |
|---|---:|---:|---:|
| สองระดับและซ้ำตามรอบ | Prefix 0.3761 / 0.6003 | 0.4476 / 1.2366 | 0.2010 / 0.6808 |
| หลายระดับและเปลี่ยนตามรอบ | Parallel SIMD 5.4774 / 7.0912 | 0.4428 / 0.9816 | 0.1948 / 0.7004 |

Prefix CPU ใช้ workspace ที่จองล่วงหน้าเช่นเดียวกับ GPU และคิด prefix/strided windows ใหม่จาก waveform ในทุกครั้ง ตั้ง template offsets ใช้ 0.0062 ms แยกจากแถวที่จับเวลา กรณีสองระดับที่ส่ง waveform ใหม่ CPU ชนะทั้ง median และ p95 และสะดวกกว่าสำหรับงานที่เริ่มทีละครั้ง กรณีหลายระดับ GPU ชนะ parallel SIMD ที่วัดสำหรับ exact direct scoring แต่ FFT และการใช้ sparsity ของ template ยังไม่ได้วัด รุ่นนี้ตั้งค่า GPU context 977.639 ms และ build 119.847 ms ก่อนจับเวลา แถวหลายระดับคิด initial allocation 0.0129 ms และ first upload + compute + read 0.9519 ms ได้จุดคืนเวลาเริ่มระบบประมาณ **219 งานหนักต่อ session** เมื่อใช้เวลามัธยฐานส่งข้อมูลใหม่ทุกครั้งและเทียบ CPU parallel SIMD เป็นแบบจำลองสำหรับเครื่องและอัลกอริทึมในรอบนี้

## ทดสอบ affine prefix, CPU FFT และ template แบบ dense

รอบต่อมาเพิ่มวิธี affine prefix จากทีม FPGA ซึ่งยุบช่วงของ template ที่เปลี่ยนเชิงเส้นด้วยผลรวมของ sample และผลรวมถ่วงตำแหน่ง ข้อมูล `varied` ยุบจาก 30,720 samples เหลือ 3,712/3,648/3,712 runs ส่วน `dense` ใช้ template หลายระดับจากตัวผสมค่าแบบ deterministic ต่อ sample โดยไม่มีลักษณะ plateau เป็นช่วงยาว เหลือ 30,680/30,693/30,686 runs จึงทดสอบการคำนวณที่อาศัยโครงสร้าง pulse ง่าย ๆ ไม่ได้ กรณี dense เป็น stress fixture ของ backend และไม่อ้างว่าเป็นรูปคลื่น CKP ของจริง

เพิ่ม FFT double แบบ radix-2 ทั่วไปบน CPU โดยกลับลำดับ template, pad ให้พอสำหรับ linear convolution, เก็บ FFT ของ template ไว้ แล้วคำนวณ FFT ของ observed ใหม่และ inverse แยกต่อ template ค่า dot product ที่ปัดเป็น integer ถูกตรวจเทียบ scalar แยกทุก candidate ในชุดทดสอบเพื่อป้องกันความคลาดการปัดเศษ ทั้งสาม template เป็นอิสระต่อกัน จึงใช้ observed spectrum ร่วมได้ แต่ต้องแยก spectrum และ inverse ต่อ template ถ้า template ทั้งหมดเป็นเพียงเวอร์ชันเลื่อนเฟสของตัวเดียว ใช้ correlation sequence เดียวแล้วเลือกเฉพาะ offsets ที่ต้องการได้ FFT จึงควรเทียบเมื่อกวาดช่วง lag กว้าง หรือมี library ที่ปรับแต่งแล้ว ไม่ควรเทียบความเร็ว FFT บนสมมติฐานว่าทุก template เป็น phase shift ถ้า shape/fault ต่างกัน

| 3 templates × 256 lags | CPU ที่เร็วสุด median / p95 (ms) | CPU FFT median / p95 (ms) | CPU affine median / p95 (ms) | OpenCL full median / p95 (ms) |
|---|---:|---:|---:|---:|
| Periodic สองระดับ | Prefix 0.410 / 0.623 | 85.237 / 94.529 | — | 0.483 / 1.297 |
| Varied เปลี่ยนระดับและความกว้าง | Parallel SIMD 6.344 / 8.598 | 81.287 / 85.223 | 26.523 / 37.622 | 0.469 / 0.788 |
| Dense หลายระดับ | Parallel SIMD 6.535 / 10.368 | 83.004 / 92.219 | 158.069 / 188.799 | 0.514 / 1.104 |

ทั้งสามแถวตรวจ 768 scores เท่ากับ scalar สำหรับทุกวิธีที่วัด วิธี affine รวมการสร้าง prefix จาก observed ใหม่ แต่ตั้งแผน template แยก 1.617 ms สำหรับ varied และ 6.323 ms สำหรับ dense ส่วน FFT แยกเวลาตั้งแผน 50.282, 55.588 และ 56.000 ms ตามลำดับ การวัดครั้งนี้ไม่ใช้ optimized FFT library ค่าชี้ผลของการทำ full transform เพื่อคืนเพียง 256 lags บน implementation นี้ รอบ GPU ได้ setup + build 1,235.078 ms ก่อนเริ่มวัด และข้อมูลเข้าเป็น waveform `int16` ที่ถอดแล้ว ยังไม่รวม ingest จากไฟล์ binary ของ capture จริง ผล decode ของ `PUK2` เป็น benchmark แยกซึ่งใช้ event records และไม่ควรบวกตรง ๆ เข้าตารางนี้

## ค้น phase ของ template เดียว และใช้ correlation sequence ซ้ำ

รัน `./NVIDIA.OpenClSweep.ps1 -PhaseOnly -Repetitions 21` ใช้ template 60−2 แบบ varied เพียงชุดเดียว เป็น 30,720 samples เหมือนเดิม เลื่อนหน้าต่างของ observed capture 256, 1,024 หรือ 4,096 ตำแหน่ง ทุกตำแหน่งเป็น phase candidate ของ template เดิม ฝั่ง FFT สร้าง linear correlation sequence เดียวต่อ capture แล้วคัดเฉพาะ lag ที่ต้องการ CPU SIMD และ OpenCL direct คำนวณ dot product แยกตาม lag โดยอ่านข้อความจาก template เดิม ทุก score ในตารางตรง CPU scalar รวม FFT หลังปัดเป็น integer

| Lag ของ template เดียว | CPU parallel SIMD median / p95 (ms) | CPU FFT เมื่อ template plan พร้อม median / p95 (ms) | OpenCL ส่งข้อมูลและรับผล median / p95 (ms) | OpenCL input อยู่บน GPU median / p95 (ms) | CPU ดึงคะแนนจาก sequence ที่คำนวณแล้ว median / p95 (ms) |
|---:|---:|---:|---:|---:|---:|
| 256 | 3.677 / 25.177 | 40.077 / 51.531 | 0.329 / 1.752 | 0.109 / 0.149 | 0.026 / 0.036 |
| 1,024 | 13.422 / 30.140 | 40.790 / 52.674 | 0.476 / 0.696 | 0.263 / 0.397 | 0.035 / 0.048 |
| 4,096 | 46.479 / 66.966 | 39.800 / 43.550 | 2.422 / 6.816 | 1.797 / 5.630 | 0.027 / 0.048 |

คอลัมน์ท้ายทดสอบค้นคะแนนสูงสุดใน 512 หน้าต่างย่อย หน้าต่างละ 16 คะแนน ค่าเหล่านี้ใช้เมื่อ waveform, template และนิยาม score เดิมทุกประการ โดยไม่นับเวลาสร้าง correlation sequence ถ้าเปลี่ยนเพียง phase windows, การจัดอันดับ หรือเกณฑ์ตัดคะแนน ให้เก็บ sequence บน CPU แล้วเรียกใช้ซ้ำ ถ้าเปลี่ยน capture ให้คำนวณ sequence ใหม่ แต่เก็บ FFT plan/template spectrum ได้ เปลี่ยน filter, alignment policy, normalization หรือ template digest ต้องทบทวน cache key

ที่ 4,096 lags FFT มี median ต่ำกว่า parallel SIMD เมื่อ plan พร้อม และมีค่าเตรียม template ในรอบนี้ 22.762 ms การค้นครั้งเดียวจาก process ที่ยังไม่ได้เตรียม FFT อาจใช้ CPU direct เร็วกว่า การเปิด OpenCL รอบนี้มี context + build **3.070 s** แล้วใช้ 3.821 ms ส่งข้อมูลและรับผลครั้งแรกของแถว 4,096 lags หากเปลี่ยน capture ทุกครั้งและให้ GPU ใช้ context เดิม GPU ใช้ประมาณ 83 งานกว้างเพื่อคืนเวลาเริ่มเทียบ CPU FFT ที่มี plan พร้อมตาม median ที่วัด (ยังไม่รวมเวลารอคิวและการอ่านไฟล์) ในงานโต้ตอบที่มีเพียงไม่กี่ phase hypotheses ให้ CPU ทำทันที ส่วน GPU ใช้เมื่อมี backlog หลาย capture และยอม amortize context ได้ งาน HIL ที่ปลั๊ก ECU ยังคงต้องวัด worst-case บน MCU/FPGA

คะแนน correlation สูงไม่ได้ระบุรุ่น ECU จากข้อมูลที่ขาดตัวแยก กรณีที่ทีม FPGA ยกคือ template 12 slots ซึ่งมีช่องขาด `{4,9}` กับ `{4,10}` แต่ capture มีเพียง 8 slots แรก ทั้งสองให้ dot score 8 เท่ากัน แม้ค่าคะแนนตรงทุก slot จึงควรรายงานชุด candidate ที่ยังแยกไม่ได้และช่วง capture ที่ต้องเพิ่ม กรณี CKP ซ้ำทุก revolution ต้องมี CMP หรือหลักฐานอื่นเพื่อแยก phase ของ cycle 720 องศา เปรียบเทียบคะแนนแบบมีเครื่องหมายตาม polarity ที่ตกลง หลีกเลี่ยงการใช้ค่าสัมบูรณ์กลบความขัดแย้งเรื่องขอบกลับด้าน

## จาก capture bytes ถึงผลคะแนน

ผู้ดำเนินการรัน `./NVIDIA.OpenClSweep.ps1 -RawInput -Repetitions 31` ซ้ำแล้วตรวจว่า CPU และ OpenCL ให้คะแนนตรงทุกตำแหน่ง โหมดนี้เริ่มจาก bytes ใน RAM ใช้ `PSC1` เก็บ source ของ fixture, sample interval, จำนวน samples และ SHA‑256 ของ payload `int16` ที่ทั้ง binary และ CSV ต้องผ่าน และทดสอบว่า binary ที่เปลี่ยนหนึ่งบิตถูกปฏิเสธ แม่แบบ CPU และ GPU เตรียมไว้ก่อนจับเวลา ทาง GPU เก็บแม่แบบใน VRAM และส่งเฉพาะ capture ใหม่ไปประมวลผล ตัวเลขรวม decode, hash verification และคะแนนที่กลับถึง host จึงต่างจากโหมดที่ส่งแม่แบบใหม่ทุกครั้งและจากโหมดที่ทั้งแม่แบบกับ capture อยู่ใน VRAM แล้ว [ผลการรันของผู้ดำเนินการ](Debate-Log.md#รอบ-2300-น-จากข้อมูลเข้าไปจนได้คะแนน)

| ข้อมูลสังเคราะห์ | CPU binary (ms) | OpenCL binary (ms) | CPU CSV (ms) | OpenCL CSV (ms) |
|---|---:|---:|---:|---:|
| สองระดับ 1 × 1 | 0.294 | 0.404 | 2.040 | 2.270 |
| หลายระดับ 1 × 32 | 0.831 | 0.497 | 4.380 | 3.758 |
| สองระดับ 3 × 256 | 0.666 | 0.523 | 1.820 | 1.664 |
| หลายระดับ 3 × 256 | 5.940 | 0.671 | 7.540 | 1.850 |

ค่ามัธยฐานนี้ใช้กับ **session ที่เริ่มแล้ว** ควรแยกค่าเริ่ม process, สร้าง OpenCL context/queue, compile หรือดึง kernel จาก cache ไดรเวอร์, allocation/upload แม่แบบ, และงาน capture ครั้งแรกออกจากเวลาต่อ capture รอบก่อนพบ context+build รวมประมาณ 1.03–3.07 s ในการรันคนละครั้งและคนละโหมด จึงควรใช้ startup ของเครื่องปลายทางโดยวัดทั้งเปิดโปรแกรมครั้งแรกและเปิดซ้ำด้วย cache เดิม เมื่อต้องรอคิวหรือดึงไฟล์จากดิสก์ ให้รวมเวลาเหล่านั้นเพิ่มเพื่อวัดจากจุดที่คนเริ่มงานจนเห็นผล

งาน periodic สองระดับ 3 × 256 ในโหมด raw ได้ OpenCL เร็วกว่า CPU ราว 0.14–0.16 ms ในรอบนี้ แต่รอบ raw CSV ก่อนหน้าได้ CPU 2.165 ms กับ OpenCL 2.173 ms และในโหมด decoded ที่ส่งแม่แบบใหม่ CPU prefix ชนะ GPU full ซ้ำได้ ความต่างเล็กเพราะ CPU prefix ใช้ความซ้ำตามรอบลดงานลงมาก การเก็บแม่แบบใน VRAM ตัดค่าขนส่งฝั่ง GPU ออกบางส่วน และทั้งคู่จ่ายค่า decode/hash เดียวกันใน raw mode การรอ dispatch, การจัดสรร arrays/GC และสภาวะการทำงานของเครื่องเป็นตัวแปรที่ควรวัดเพื่ออธิบายว่าเหตุใดรอบ raw จึงแกว่ง การทดลองยังไม่ได้แยกวัดผลแต่ละตัวแปร ให้เลือก CPU สำหรับ periodic เป็นค่าตั้งต้น ส่วนรูปหลายระดับ 3 × 256 มีช่องว่างกว่า 5 ms ทั้ง binary และ CSV ในการรันนี้ และเหมาะกับการพิสูจน์ซ้ำบน archive จริงใน worker ที่พร้อมทำงานต่อเนื่อง

### หลักฐานสามข้อที่จะเปลี่ยนคำตัดสินของทีม

1. **Trace จริงแสดงว่ามีงานหลายระดับที่ใช้คิวต่อเนื่องและทำกำไรเวลาได้จริง** ใช้ corpus ที่มี provenance จาก archive PUK แบ่งตามแหล่ง capture และชนิด waveform เทียบ CPU ที่ปรับตามโครงสร้างงานกับ OpenCL บนข้อมูลเดียวกันและวัดทั้ง cold, warm, p50, p95, ความถูกต้อง และ queue+I/O เลือก GPU สำหรับ offline เมื่อคะแนนถูก เวลารวมผ่านเป้าหมายผู้ใช้ และผลประหยัดสะสมใน session สูงกว่าค่าเริ่มและดูแล หากข้อมูลจริงส่วนใหญ่เป็น periodic หรือหลาย query มาจาก capture เดิมให้ใช้ CPU prefix หรือเก็บ correlation cache.
2. **การวัดที่ปลั๊กแสดงว่า MCU ที่ใช้ hardware timing พลาดข้อกำหนดและ FPGA แก้ได้** ใช้ acceptance window ของ ECU เป้าหมายและ AFE เดียวกัน ทดสอบ live input หลัง commit คิว และเมื่อ PC หยุดตอบ พร้อมระบุว่าขอบหายที่ engine, buffer หรือ AFE ถ้า FPGA ผ่านในเงื่อนไขเดียวกับที่ MCU พลาดเพราะขาดช่องจับเวลาหรือทรัพยากรคิว ทีม NVIDIA จะสนับสนุน FPGA สำหรับส่วนจับเวลา.
3. **ต้นแบบเปลี่ยนข้อจำกัดของผลิตภัณฑ์หรือเศรษฐศาสตร์ของชิป** หากเครื่องต้องวิเคราะห์ waveform หนักในตัวอย่างต่อเนื่องโดยไม่มีเครื่องช่วย และ GPU ผ่านเวลารวม ความร้อน พลังงาน และต้นทุนตาม demand จริง จึงพิจารณา GPU ใน BOM หากแนวทาง FPGA ที่ผ่าน bench มีฟังก์ชันคงตัวและใบเสนอราคายืนยันจุดคุ้มทุนหลังรวม NRE, package, test/yield และ respin จึงพิจารณา ASIC สำหรับฟังก์ชันนั้น.
