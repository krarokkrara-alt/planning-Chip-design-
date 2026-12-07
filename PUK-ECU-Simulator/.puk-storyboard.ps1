$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$scenes = Get-Content -Raw -Encoding utf8 (Join-Path $PSScriptRoot 'video-scenes.json') | ConvertFrom-Json
$work = New-Item -Force -ItemType Directory (Join-Path $PSScriptRoot '.puk-voice-work')
$image = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot 'PUK-Simulator-Architecture.png'))
$bmp = [Drawing.Bitmap]::new(1280,720)
$g = [Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.InterpolationMode = 'HighQualityBicubic'
$g.TextRenderingHint = 'AntiAliasGridFit'
$paper = '#081624'
$white = '#f8fbff'
$muted = '#acc6df'
$blue = '#7dbbff'
$green = '#65e4c4'
$orange = '#ffcf92'

function Brush($hex) { [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($hex)) }
function Fill($x,$y,$w,$h,$hex) {
    $b = Brush $hex
    try { $g.FillRectangle($b,[float]$x,[float]$y,[float]$w,[float]$h) } finally { $b.Dispose() }
}
function Caption($value,$x,$y,$size,$hex,$bold=$false,$maxWidth=1160) {
    $color = Brush $hex
    try {
        do {
            $font = [Drawing.Font]::new('Tahoma',$size,$(if($bold){'Bold'}else{'Regular'}),[Drawing.GraphicsUnit]::Pixel)
            if ($g.MeasureString($value,$font).Width -le $maxWidth -or $size -le 18) { break }
            $font.Dispose()
            $size--
        } while ($true)
        try { $g.DrawString($value,$font,$color,[float]$x,[float]$y) } finally { $font.Dispose() }
    } finally { $color.Dispose() }
}
function Plot($color,[Drawing.Point[]]$points) {
    $pen = [Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml($color),4)
    try { $g.DrawLines($pen,$points) } finally { $pen.Dispose() }
}
function Wave($x,$y,$duration,$accent) {
    Plot $accent @(
        [Drawing.Point]::new($x,$y), [Drawing.Point]::new($x+65,$y),
        [Drawing.Point]::new($x+65,$y-43), [Drawing.Point]::new($x+65+$duration,$y-43),
        [Drawing.Point]::new($x+65+$duration,$y), [Drawing.Point]::new($x+450,$y)
    )
}
function Nodes($labels,$active) {
    foreach($n in 0..($labels.Count-1)){
        $y = 259+($n*109)
        if($n -gt 0){ Fill 958 ($y-31) 4 31 '#365575' }
        $accent = if($n -eq $active){$green}else{$blue}
        Fill 735 $y 480 76 '#173650'
        Fill 735 $y 5 76 $accent
        Caption $labels[$n] 760 ($y+20) 28 $accent $true 440
    }
}
function Bars($highlight) {
    Caption 'เวลาต่อชุด (ms) · ยิ่งน้อยยิ่งเร็ว' 737 222 21 $muted $false 475
    $labels=@('CPU · พัลส์ซ้ำ','GPU · พัลส์ซ้ำ','CPU · หลายระดับ','GPU · หลายระดับ')
    $values=@(0.410,0.483,6.344,0.469)
    for($j=0;$j -lt 4;$j++){
        $y=259+$j*72
        $color=if($j%2 -eq 0){$green}else{$blue}
        Caption $labels[$j] 736 $y 19 $white $true 230
        Caption ('{0:F3}' -f $values[$j]) 1114 $y 20 $white $true 95
        Fill 740 ($y+30) 455 9 '#263e56'
        Fill 740 ($y+30) ([int](455*$values[$j]/7)) 9 $color
    }
}
function Paint($index,$beat) {
    $scene=$scenes[$index]
    $g.Clear([Drawing.ColorTranslator]::FromHtml($paper))
    Fill 0 0 1280 7 $green
    Caption 'P.U.K CAR SERVICE' 63 34 20 $green $true
    Caption $scene.title 62 82 51 $white $true
    Caption $scene.kicker 65 157 26 $muted
    if($index -eq 3){
        $g.DrawImage($image,[Drawing.Rectangle]::new(465,185,753,502))
        for($j=0;$j -lt 3;$j++){
            $color=if($j -eq $beat){$green}else{$muted}
            Caption $scene.lines[$j] 69 (257+$j*88) 24 $color ($j -eq $beat) 372
        }
    } else {
        Fill 722 213 501 387 '#10283d'
        for($j=0;$j -lt 3;$j++){
            $row=244+$j*104
            $accent=if($j -eq $beat){$green}else{$blue}
            Fill 67 $row 618 72 $(if($j -eq $beat){'#17413f'}else{'#112a40'})
            Fill 67 $row 4 72 $accent
            Caption $scene.lines[$j] 85 ($row+20) 27 $(if($j -eq $beat){$white}else{$muted}) ($j -eq $beat) 578
        }
        switch($index){
            0 { Wave 746 405 170 $green; Caption 'จากสัญญาณไปสู่ผลวัด' 746 459 25 $white $true }
            1 { Nodes @('โค้ดและไฟล์เดิม','โปรไฟล์ตามรุ่น ECU','ข้อมูลที่วัดจริง') $beat }
            2 { Caption 'ขอบขึ้นเกิดพร้อมกัน' 745 244 24 $muted; Wave 745 353 134 $green; Wave 745 455 277 $blue; Caption 'Δ ความกว้าง 60 µs' 747 516 28 $white $true }
            4 { Caption '800 RPM' 747 250 54 $green $true; Caption '34 ขอบขาขึ้นต่อรอบ' 750 333 28 $white; Wave 745 453 100 $blue; Caption 'ค่าคาดจากโค้ด 36−2' 748 504 23 $muted }
            5 { Nodes @('เว็บ · จอ · Serial','ตัวตั้งเวลาภายใน MCU','ขั้วต่อและวงจรแปลง') $beat }
            6 { Caption 'IGT  ·  สุ่มเวลาเข้า' 747 250 25 $blue $true; Wave 745 352 70 $blue; Caption 'IGF  ·  จับเวลาตอบกลับ' 747 402 25 $green $true; Wave 767 510 106 $green }
            7 { Bars $beat }
            8 { Nodes @('อ่านและถอดข้อมูล','ประมวลผลหรือใช้ผลเดิม','คืนคะแนนและตรวจความถูกต้อง') $beat }
            9 { Nodes @('MCU · จุดเริ่ม','FPGA · เมื่อวัดแล้วจำเป็น','ASIC · เมื่อผลิตแล้วคุ้ม') $beat }
            10 { Nodes @('วัด Mega 2560 / 3ZZ-FE','เทียบ ESP32 ด้วยชุดเดิม','ตัดสินจาก trace จริง') $beat }
        }
    }
    Fill 67 685 1149 3 '#2c4760'
    Fill 67 685 ([int](1149*($index*3+$beat+1)/($scenes.Count*3))) 3 $green
    if($index -ne 3){Caption ('{0:00} / {1:00}' -f ($index+1),$scenes.Count) 1130 642 17 $muted}
    $name='shot-{0:00}-{1}.png' -f ($index+1),$beat
    $bmp.Save((Join-Path $work.FullName $name),[Drawing.Imaging.ImageFormat]::Png)
}
try {
    for($i=0;$i -lt $scenes.Count;$i++){ for($beat=0;$beat -lt 3;$beat++){ Paint $i $beat } }
} finally {
    $image.Dispose()
    $g.Dispose()
    $bmp.Dispose()
}
