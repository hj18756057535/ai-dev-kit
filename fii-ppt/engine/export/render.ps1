# Render the actual saved file without showing a document window or closing user sessions.
param([string]$Path, [string]$OutDir)
$ErrorActionPreference = 'Stop'
$app = New-Object -ComObject PowerPoint.Application
$deck = $null
try {
    $deck = $app.Presentations.Open((Resolve-Path -LiteralPath $Path).Path, -1, 0, 0)
    function Test-TextBounds($shape, $id, $isCell = $false) {
        if ($shape.HasTextFrame -and $shape.TextFrame.HasText) {
            $range = $shape.TextFrame.TextRange
            # PowerPoint exposes cell text bounds relative to the cell's anchor.
            $outside = !$isCell -and (($range.BoundLeft -lt -1) -or ($range.BoundTop -lt -1) -or
                ($range.BoundLeft + $range.BoundWidth -gt $deck.PageSetup.SlideWidth + 1) -or
                ($range.BoundTop + $range.BoundHeight -gt $deck.PageSetup.SlideHeight + 1))
            if ($outside -or ($range.BoundWidth -gt ($shape.Width + 2)) -or
                ($range.BoundHeight -gt ($shape.Height + 2))) {
                Write-Output "ERROR $id overflow"
            }
            if ($shape.Name -eq 'Subtitle' -and $range.Lines().Count -gt 1) {
                Write-Output "WARN $id multiline subtitle"
            }
        }
    }
    foreach ($slide in $deck.Slides) {
        $n = $slide.SlideIndex
        foreach ($shape in $slide.Shapes) {
            Test-TextBounds $shape "$n/$($shape.Id)"
            if ($shape.HasTable) {
                $r = 0
                foreach ($row in $shape.Table.Rows) {
                    $r++
                    $c = 0
                    foreach ($cell in $row.Cells) {
                        $c++
                        Test-TextBounds $cell.Shape "$n/table/$($shape.Id)/$r/$c" $true
                    }
                }
            }
        }
        $slide.Export((Join-Path $OutDir "page-$n.png"), 'PNG', 1600, 900)
    }
} finally {
    if ($deck) {
        $deck.Close()
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($deck)
    }
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
}
