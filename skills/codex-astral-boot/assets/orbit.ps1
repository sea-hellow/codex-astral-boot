# Draw an original orbit and a four-point star. The ICO is only a compiler input.
param([Parameter(Mandatory=$true)][string]$Destination)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
function Get-OrbitFrame([int]$Size) {
    $image=[Drawing.Bitmap]::new($Size,$Size,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics=[Drawing.Graphics]::FromImage($image)
    $buffer=[IO.MemoryStream]::new()
    $circle=[Drawing.RectangleF]::new(5,5,246,246)
    $planet=[Drawing.RectangleF]::new(58,58,140,140)
    $sky=[Drawing.Drawing2D.LinearGradientBrush]::new($circle,[Drawing.Color]::FromArgb(31,33,77),[Drawing.Color]::FromArgb(8,12,34),65.0)
    $body=[Drawing.Drawing2D.LinearGradientBrush]::new($planet,[Drawing.Color]::FromArgb(155,209,255),[Drawing.Color]::FromArgb(95,51,188),60.0)
    $ring=[Drawing.Pen]::new([Drawing.Color]::FromArgb(252,211,133),11)
    $rim=[Drawing.Pen]::new([Drawing.Color]::FromArgb(162,161,244),5)
    try{
        $graphics.SmoothingMode='AntiAlias'
        $graphics.ScaleTransform(($Size/256.0),($Size/256.0))
        $graphics.FillEllipse($sky,$circle)
        $graphics.DrawEllipse($rim,$circle)
        $graphics.TranslateTransform(128,128)
        $graphics.RotateTransform(-27)
        $graphics.DrawEllipse($ring,-112,-30,224,60)
        $graphics.FillEllipse($body,-70,-70,140,140)
        $graphics.DrawArc($ring,-112,-30,224,60,0,180)
        $graphics.RotateTransform(27)
        $points=[Drawing.PointF[]]@(
            [Drawing.PointF]::new(40,-108),[Drawing.PointF]::new(47,-77),
            [Drawing.PointF]::new(73,-69),[Drawing.PointF]::new(47,-61),
            [Drawing.PointF]::new(40,-30),[Drawing.PointF]::new(33,-61),
            [Drawing.PointF]::new(7,-69),[Drawing.PointF]::new(33,-77)
        )
        $graphics.FillPolygon([Drawing.Brushes]::White,$points)
        $image.Save($buffer,[Drawing.Imaging.ImageFormat]::Png)
        return ,$buffer.ToArray()
    }finally{
        foreach($obj in $ring,$rim,$sky,$body,$graphics,$image,$buffer){$obj.Dispose()}
    }
}
$sizes=@(16,24,32,48,64,128,256)
$images=@{}
foreach($size in $sizes){$images[$size]=Get-OrbitFrame $size}
$writer=[IO.BinaryWriter]::new([IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write))
try{
    $writer.Write([uint16]0)
    $writer.Write([uint16]1)
    $writer.Write([uint16]$sizes.Count)
    $offset=6+16*$sizes.Count
    foreach($size in $sizes){
        $writer.Write([byte]($size%256))
        $writer.Write([byte]($size%256))
        $writer.Write([uint16]0)
        $writer.Write([uint16]1)
        $writer.Write([uint16]32)
        $writer.Write([int]$images[$size].Length)
        $writer.Write([int]$offset)
        $offset+=$images[$size].Length
    }
    foreach($size in $sizes){$writer.Write([byte[]]$images[$size])}
}finally{$writer.Dispose()}
