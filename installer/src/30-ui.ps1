Add-Type -AssemblyName System.Drawing | Out-Null

$script:UiState = @{
    Form = $null
    Pages = @()
    CurrentPage = 0
    StepNumbers = @()
    StepTitles = @()
    StepSubtitles = @()
    SelectedAction = 'Install'
    UpdatingAction = $false
    ActionRadios = @{}
    ActionCards = @{}
    Fields = @{}
    BrowseButtons = @{}
    FormSections = @()
    LoadedConfig = $null
    InstallDefaults = $null
    WorkerProcess = $null
    WorkerBusy = $false
    WorkerCompleted = $false
    WorkerSuccess = $false
    WorkerCanceled = $false
    WorkerResult = $null
    WorkerStatus = $null
    WorkerStartedAt = $null
    JobDir = ''
    ConfigPath = ''
    LogPath = ''
    StatusPath = ''
    ResultPath = ''
    StdOutPath = ''
    StdErrPath = ''
    LogReader = $null
    LogStream = $null
    Timer = $null
    Closing = $false
    FromWrapper = $false
    SmokeMode = $false
}

$script:ColorBg = [Drawing.Color]::FromArgb(245, 247, 245)
$script:ColorCard = [Drawing.Color]::White
$script:ColorInk = [Drawing.Color]::FromArgb(20, 34, 27)
$script:ColorMuted = [Drawing.Color]::FromArgb(95, 111, 103)
$script:ColorAccent = [Drawing.Color]::FromArgb(47, 125, 91)
$script:ColorAccentDark = [Drawing.Color]::FromArgb(28, 83, 60)
$script:ColorSuccess = [Drawing.Color]::FromArgb(35, 114, 76)
$script:ColorWarning = [Drawing.Color]::FromArgb(156, 96, 14)
$script:ColorWarningBg = [Drawing.Color]::FromArgb(255, 248, 231)
$script:ColorError = [Drawing.Color]::FromArgb(166, 58, 51)
$script:ColorErrorBg = [Drawing.Color]::FromArgb(253, 237, 235)
$script:ColorBorder = [Drawing.Color]::FromArgb(218, 228, 221)
$script:ColorSidebar = [Drawing.Color]::FromArgb(16, 42, 31)
$script:ColorSidebarMuted = [Drawing.Color]::FromArgb(154, 188, 170)
$script:ColorSoftGreen = [Drawing.Color]::FromArgb(238, 247, 241)
$script:ColorFieldLocked = [Drawing.Color]::FromArgb(241, 245, 242)

function Initialize-UiTheme {
    Add-Type -AssemblyName System.Windows.Forms | Out-Null
    Add-Type -AssemblyName System.Drawing | Out-Null
    try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
    try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }
}

function New-UiFont {
    param(
        [double]$Size = 9.75,
        [switch]$Bold,
        [string]$Family = 'Segoe UI'
    )
    $style = [Drawing.FontStyle]::Regular
    if ($Bold) { $style = [Drawing.FontStyle]::Bold }
    return New-Object Drawing.Font($Family, [single]$Size, $style, [Drawing.GraphicsUnit]::Point)
}

function New-UiLabel {
    param(
        [string]$Text = '',
        [double]$Size = 9.75,
        [Drawing.Color]$Color = $script:ColorInk,
        [switch]$Bold,
        [string]$Align = 'MiddleLeft'
    )
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.AutoSize = $false
    $label.Font = New-UiFont -Size $Size -Bold:$Bold
    $label.ForeColor = $Color
    $label.BackColor = [Drawing.Color]::Transparent
    $label.TextAlign = $Align
    $label.Margin = New-Object System.Windows.Forms.Padding(0)
    return $label
}

function New-UiButton {
    param(
        [string]$Text,
        [switch]$Primary,
        [switch]$Small
    )
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $button.UseVisualStyleBackColor = $false
    $button.Cursor = [System.Windows.Forms.Cursors]::Hand
    $button.Font = New-UiFont -Size $(if ($Small) { 8.75 } else { 9.5 }) -Bold:$Primary
    $button.Height = if ($Small) { 30 } else { 38 }
    $button.Margin = New-Object System.Windows.Forms.Padding(0)
    $button.FlatAppearance.BorderSize = 1
    if ($Primary) {
        $button.BackColor = $script:ColorAccent
        $button.ForeColor = [Drawing.Color]::White
        $button.FlatAppearance.BorderColor = $script:ColorAccent
        $button.FlatAppearance.MouseOverBackColor = $script:ColorAccentDark
        $button.FlatAppearance.MouseDownBackColor = $script:ColorAccentDark
    }
    else {
        $button.BackColor = [Drawing.Color]::White
        $button.ForeColor = $script:ColorInk
        $button.FlatAppearance.BorderColor = $script:ColorBorder
        $button.FlatAppearance.MouseOverBackColor = $script:ColorSoftGreen
        $button.FlatAppearance.MouseDownBackColor = [Drawing.Color]::FromArgb(226, 239, 231)
    }
    return $button
}

function New-UiTextBox {
    $box = New-Object System.Windows.Forms.TextBox
    $box.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $box.Font = New-UiFont -Size 9.75
    $box.BackColor = [Drawing.Color]::White
    $box.ForeColor = $script:ColorInk
    $box.Margin = New-Object System.Windows.Forms.Padding(0, 6, 10, 5)
    return $box
}

function Add-UiRowStyle {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [double]$Height,
        [System.Windows.Forms.SizeType]$SizeType = [System.Windows.Forms.SizeType]::Absolute
    )
    $style = New-Object System.Windows.Forms.RowStyle
    $style.SizeType = $SizeType
    if ($SizeType -eq [System.Windows.Forms.SizeType]::Absolute) { $style.Height = [single]$Height }
    [void]$Table.RowStyles.Add($style)
    $Table.RowCount = $Table.RowCount + 1
}

function Add-UiControl {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [System.Windows.Forms.Control]$Control,
        [int]$Row,
        [int]$Column,
        [int]$ColumnSpan = 1
    )
    $Table.Controls.Add($Control, $Column, $Row)
    if ($ColumnSpan -gt 1) { $Table.SetColumnSpan($Control, $ColumnSpan) }
}

function Add-UiSectionHeader {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$Title,
        [string]$Subtitle
    )
    Add-UiRowStyle -Table $Table -Height 28
    $titleLabel = New-UiLabel -Text $Title -Size 11.5 -Bold -Color $script:ColorInk
    $titleLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $titleLabel.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 2)
    Add-UiControl -Table $Table -Control $titleLabel -Row ($Table.RowCount - 1) -Column 0 -ColumnSpan 3

    Add-UiRowStyle -Table $Table -Height 22
    $subLabel = New-UiLabel -Text $Subtitle -Size 8.75 -Color $script:ColorMuted
    $subLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $subLabel.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    Add-UiControl -Table $Table -Control $subLabel -Row ($Table.RowCount - 1) -Column 0 -ColumnSpan 3
}

function New-UiSection {
    param(
        [string]$Title,
        [string]$Subtitle,
        [int]$Width = 780
    )
    $table = New-Object System.Windows.Forms.TableLayoutPanel
    $table.ColumnCount = 3
    $table.RowCount = 0
    $table.AutoSize = $true
    $table.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $table.BackColor = [Drawing.Color]::FromArgb(252, 253, 252)
    $table.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 14)
    $table.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 14)
    $table.Width = $Width
    $table.MinimumSize = New-Object Drawing.Size($Width, 0)
    $table.GrowStyle = [System.Windows.Forms.TableLayoutPanelGrowStyle]::AddRows
    $col1 = New-Object System.Windows.Forms.ColumnStyle
    $col1.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $col1.Width = 148
    [void]$table.ColumnStyles.Add($col1)
    $col2 = New-Object System.Windows.Forms.ColumnStyle
    $col2.SizeType = [System.Windows.Forms.SizeType]::Percent
    $col2.Width = 100
    [void]$table.ColumnStyles.Add($col2)
    $col3 = New-Object System.Windows.Forms.ColumnStyle
    $col3.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $col3.Width = 112
    [void]$table.ColumnStyles.Add($col3)
    $table.Add_Paint({
        param($sender, $eventArgs)
        $pen = New-Object Drawing.Pen($script:ColorBorder, 1)
        $eventArgs.Graphics.DrawRectangle($pen, 0, 0, $sender.Width - 1, $sender.Height - 1)
        $pen.Dispose()
    })
    Add-UiSectionHeader -Table $table -Title $Title -Subtitle $Subtitle
    return $table
}

function Add-UiFormField {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$LabelText,
        [System.Windows.Forms.Control]$Control,
        [System.Windows.Forms.Control]$Button = $null,
        [double]$Height = 38
    )
    Add-UiRowStyle -Table $Table -Height $Height
    $row = $Table.RowCount - 1
    $label = New-UiLabel -Text $LabelText -Size 9 -Color $script:ColorMuted
    $label.Dock = [System.Windows.Forms.DockStyle]::Fill
    $label.Margin = New-Object System.Windows.Forms.Padding(0, 6, 10, 4)
    Add-UiControl -Table $Table -Control $label -Row $row -Column 0
    $Control.Dock = [System.Windows.Forms.DockStyle]::Fill
    Add-UiControl -Table $Table -Control $Control -Row $row -Column 1
    if ($null -ne $Button) {
        $Button.Dock = [System.Windows.Forms.DockStyle]::Fill
        $Button.Margin = New-Object System.Windows.Forms.Padding(0, 5, 0, 5)
        Add-UiControl -Table $Table -Control $Button -Row $row -Column 2
    }
    else {
        $filler = New-UiLabel -Text '' -Size 8
        Add-UiControl -Table $Table -Control $filler -Row $row -Column 2
    }
}

function Add-UiHint {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$Text,
        [double]$Height = 30,
        [Drawing.Color]$Color = $script:ColorMuted
    )
    Add-UiRowStyle -Table $Table -Height $Height
    $row = $Table.RowCount - 1
    $label = New-UiLabel -Text $Text -Size 8.5 -Color $Color
    $label.Dock = [System.Windows.Forms.DockStyle]::Fill
    $label.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 4)
    Add-UiControl -Table $Table -Control $label -Row $row -Column 0 -ColumnSpan 3
    return $label
}

function New-WizardPage {
    param(
        [string]$Eyebrow,
        [string]$Title,
        [string]$Subtitle
    )
    $page = New-Object System.Windows.Forms.Panel
    $page.Dock = [System.Windows.Forms.DockStyle]::Fill
    $page.BackColor = $script:ColorCard
    $page.Visible = $false

    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 2
    $layout.BackColor = $script:ColorCard
    $rowHeader = New-Object System.Windows.Forms.RowStyle
    $rowHeader.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $rowHeader.Height = 106
    [void]$layout.RowStyles.Add($rowHeader)
    $rowBody = New-Object System.Windows.Forms.RowStyle
    $rowBody.SizeType = [System.Windows.Forms.SizeType]::Percent
    $rowBody.Height = 100
    [void]$layout.RowStyles.Add($rowBody)

    $header = New-Object System.Windows.Forms.Panel
    $header.Dock = [System.Windows.Forms.DockStyle]::Fill
    $header.BackColor = $script:ColorCard
    $header.Padding = New-Object System.Windows.Forms.Padding(30, 20, 30, 0)
    $eyebrowLabel = New-UiLabel -Text $Eyebrow -Size 8.5 -Bold -Color $script:ColorAccent
    $eyebrowLabel.Location = New-Object Drawing.Point(30, 20)
    $eyebrowLabel.Size = New-Object Drawing.Size(600, 18)
    $titleLabel = New-UiLabel -Text $Title -Size 21 -Bold -Color $script:ColorInk
    $titleLabel.Location = New-Object Drawing.Point(30, 38)
    $titleLabel.Size = New-Object Drawing.Size(760, 40)
    $titleLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $subLabel = New-UiLabel -Text $Subtitle -Size 9.5 -Color $script:ColorMuted
    $subLabel.Location = New-Object Drawing.Point(30, 78)
    $subLabel.Size = New-Object Drawing.Size(760, 22)
    $subLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $header.Controls.Add($eyebrowLabel)
    $header.Controls.Add($titleLabel)
    $header.Controls.Add($subLabel)

    $body = New-Object System.Windows.Forms.Panel
    $body.Dock = [System.Windows.Forms.DockStyle]::Fill
    $body.BackColor = $script:ColorCard
    $body.Padding = New-Object System.Windows.Forms.Padding(30, 0, 30, 18)

    $layout.Controls.Add($header, 0, 0)
    $layout.Controls.Add($body, 0, 1)
    $page.Controls.Add($layout)

    return [pscustomobject]@{
        Page = $page
        Header = $header
        Body = $body
        EyebrowLabel = $eyebrowLabel
        TitleLabel = $titleLabel
        SubtitleLabel = $subLabel
    }
}

function New-ActionCard {
    param(
        [string]$Action,
        [string]$Title,
        [string]$Description,
        [int]$Index
    )
    $card = New-Object System.Windows.Forms.Panel
    $card.Dock = [System.Windows.Forms.DockStyle]::Fill
    $card.BackColor = [Drawing.Color]::FromArgb(250, 252, 250)
    $card.Margin = if ($Index -lt 2) { New-Object System.Windows.Forms.Padding(0, 0, 12, 0) } else { New-Object System.Windows.Forms.Padding(0) }
    $card.Cursor = [System.Windows.Forms.Cursors]::Hand
    $card.Tag = $Action

    $radio = New-Object System.Windows.Forms.RadioButton
    $radio.Text = $Title
    $radio.Font = New-UiFont -Size 14 -Bold
    $radio.ForeColor = $script:ColorInk
    $radio.BackColor = [Drawing.Color]::Transparent
    $radio.AutoSize = $false
    $radio.Size = New-Object Drawing.Size(270, 32)
    $radio.Location = New-Object Drawing.Point(18, 18)
    $radio.Tag = $Action
    $radio.Cursor = [System.Windows.Forms.Cursors]::Hand
    $radio.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
    $radio.Add_CheckedChanged({
        if ($this.Checked) { Set-UiAction -Action ([string]$this.Tag) }
    })

    $desc = New-UiLabel -Text $Description -Size 9 -Color $script:ColorMuted
    $desc.Location = New-Object Drawing.Point(18, 58)
    $desc.Size = New-Object Drawing.Size(220, 106)
    $desc.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $desc.Name = 'ActionDescription'

    $select = New-UiLabel -Text 'SELECT' -Size 8 -Bold -Color $script:ColorAccent
    $select.Location = New-Object Drawing.Point(18, 172)
    $select.Size = New-Object Drawing.Size(80, 18)

    $card.Controls.Add($radio)
    $card.Controls.Add($desc)
    $card.Controls.Add($select)
    $card.Add_Click({ Set-UiAction -Action ([string]$this.Tag) })
    $desc.Add_Click({ Set-UiAction -Action ([string]$this.Tag) })
    $card.Add_Resize({
        param($sender, $eventArgs)
        $description = $sender.Controls | Where-Object { $_.Name -eq 'ActionDescription' } | Select-Object -First 1
        if ($null -ne $description) {
            $description.Width = [Math]::Max(150, $sender.ClientSize.Width - 36)
        }
    })
    $card.Add_Paint({
        param($sender, $eventArgs)
        $selected = ($script:UiState.SelectedAction -eq [string]$sender.Tag)
        $borderColor = if ($selected) { $script:ColorAccent } else { $script:ColorBorder }
        $pen = New-Object Drawing.Pen($borderColor, $(if ($selected) { 2 } else { 1 }))
        $eventArgs.Graphics.DrawRectangle($pen, 0, 0, $sender.Width - 1, $sender.Height - 1)
        if ($selected) {
            $brush = New-Object Drawing.SolidBrush($script:ColorAccent)
            $eventArgs.Graphics.FillRectangle($brush, 0, 0, 5, $sender.Height)
            $brush.Dispose()
        }
        $pen.Dispose()
    })

    $script:UiState.ActionRadios[$Action] = $radio
    $script:UiState.ActionCards[$Action] = $card
    return @{ Card = $card; Radio = $radio; SelectLabel = $select }
}

function New-ActionPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 1 OF 5' -Title 'Choose an action' -Subtitle 'Install a new isolated Godot build, repair an existing build, or remove one cleanly.'
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 3
    $layout.BackColor = $script:ColorCard
    $cardsRow = New-Object System.Windows.Forms.RowStyle
    $cardsRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $cardsRow.Height = 220
    [void]$layout.RowStyles.Add($cardsRow)
    $infoRow = New-Object System.Windows.Forms.RowStyle
    $infoRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $infoRow.Height = 104
    [void]$layout.RowStyles.Add($infoRow)
    $fillRow = New-Object System.Windows.Forms.RowStyle
    $fillRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $fillRow.Height = 100
    [void]$layout.RowStyles.Add($fillRow)

    $cards = New-Object System.Windows.Forms.TableLayoutPanel
    $cards.Dock = [System.Windows.Forms.DockStyle]::Fill
    $cards.ColumnCount = 3
    $cards.RowCount = 1
    for ($i = 0; $i -lt 3; $i++) {
        $col = New-Object System.Windows.Forms.ColumnStyle
        $col.SizeType = [System.Windows.Forms.SizeType]::Percent
        $col.Width = [single](100 / 3)
        [void]$cards.ColumnStyles.Add($col)
    }
    $row = New-Object System.Windows.Forms.RowStyle
    $row.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $row.Height = 204
    [void]$cards.RowStyles.Add($row)
    $installCard = New-ActionCard -Action 'Install' -Index 0 -Title 'Install' -Description 'Clone or import a Godot fork, install local build tools, and compile the editor here.'
    $repairCard = New-ActionCard -Action 'Repair' -Index 1 -Title 'Repair' -Description 'Keep App Home projects, reinstall the checkout and tools, then rebuild this instance.'
    $uninstallCard = New-ActionCard -Action 'Uninstall' -Index 2 -Title 'Uninstall' -Description 'Remove the checkout, local dependencies, and launchers. App Home projects are kept.'
    [void]$cards.Controls.Add($installCard.Card, 0, 0)
    [void]$cards.Controls.Add($repairCard.Card, 1, 0)
    [void]$cards.Controls.Add($uninstallCard.Card, 2, 0)

    $info = New-Object System.Windows.Forms.Panel
    $info.Dock = [System.Windows.Forms.DockStyle]::Fill
    $info.BackColor = $script:ColorSoftGreen
    $info.Margin = New-Object System.Windows.Forms.Padding(0, 14, 0, 0)
    $info.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 12)
    $infoLabel = New-UiLabel -Text 'ONEDRIVE GUARD' -Size 8.5 -Bold -Color $script:ColorAccent
    $infoLabel.Location = New-Object Drawing.Point(16, 12)
    $infoLabel.Size = New-Object Drawing.Size(240, 18)
    $infoBody = New-UiLabel -Text 'Every installer-managed file stays outside OneDrive. The wizard rejects OneDrive destinations, and temporary files/caches are redirected to local folders. Only the three paths you explicitly choose are written.' -Size 9 -Color $script:ColorMuted
    $infoBody.Location = New-Object Drawing.Point(16, 32)
    $infoBody.Size = New-Object Drawing.Size(740, 48)
    $infoBody.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $infoBody.Name = 'OneDriveBody'
    $info.Controls.Add($infoLabel)
    $info.Controls.Add($infoBody)
    $info.Add_Resize({
        param($sender, $eventArgs)
        $body = $sender.Controls | Where-Object { $_.Name -eq 'OneDriveBody' } | Select-Object -First 1
        if ($null -ne $body) {
            $body.Width = [Math]::Max(300, $sender.ClientSize.Width - 32)
            $body.Height = [Math]::Max(32, $sender.ClientSize.Height - 38)
        }
    })

    $layout.Controls.Add($cards, 0, 0)
    $layout.Controls.Add($info, 0, 1)
    $pageInfo.Body.Controls.Add($layout)
    return $pageInfo
}

function New-ConfigPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 2 OF 5' -Title 'Configure this instance' -Subtitle 'Each fork/import gets its own install directory, App Home, AppData folder, and debug port.'
    $flow = New-Object System.Windows.Forms.FlowLayoutPanel
    $flow.Dock = [System.Windows.Forms.DockStyle]::Fill
    $flow.AutoScroll = $true
    $flow.FlowDirection = [System.Windows.Forms.FlowDirection]::TopDown
    $flow.WrapContents = $false
    $flow.BackColor = $script:ColorCard
    $flow.Padding = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
    $pageInfo.Body.Controls.Add($flow)

    $dest = New-UiSection -Title 'Destinations' -Subtitle 'All three paths must be distinct and outside OneDrive.'
    $installBox = New-UiTextBox
    $installBrowse = New-UiButton -Text 'Browse...' -Small
    $installBrowse.Tag = 'InstallDir'
    Add-UiFormField -Table $dest -LabelText 'Install directory' -Control $installBox -Button $installBrowse

    $appHomeBox = New-UiTextBox
    $appHomeBrowse = New-UiButton -Text 'Browse...' -Small
    $appHomeBrowse.Tag = 'AppHome'
    Add-UiFormField -Table $dest -LabelText 'App Home (projects)' -Control $appHomeBox -Button $appHomeBrowse

    $appDataBox = New-UiTextBox
    $appDataBrowse = New-UiButton -Text 'Browse...' -Small
    $appDataBrowse.Tag = 'AppData'
    Add-UiFormField -Table $dest -LabelText 'AppData Local folder' -Control $appDataBox -Button $appDataBrowse

    $destHint = Add-UiHint -Table $dest -Text 'App Home holds your projects/assets and is preserved by Repair and Uninstall. AppData holds isolated editor settings, user:// data, and caches. The installer never uses a shared Godot AppData folder.' -Height 44
    Add-UiRowStyle -Table $dest -Height 24
    $configState = New-UiLabel -Text 'No saved instance loaded.' -Size 8.5 -Color $script:ColorMuted
    $configState.Dock = [System.Windows.Forms.DockStyle]::Fill
    $configState.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 2)
    Add-UiControl -Table $dest -Control $configState -Row ($dest.RowCount - 1) -Column 0 -ColumnSpan 3

    $repo = New-UiSection -Title 'Repository sources' -Subtitle 'The fork is cloned unless an imported folder/archive is provided.'
    $upstreamBox = New-UiTextBox
    Add-UiFormField -Table $repo -LabelText 'Upstream repo URL' -Control $upstreamBox
    $sourceBox = New-UiTextBox
    Add-UiFormField -Table $repo -LabelText 'Fork repo URL' -Control $sourceBox
    $importedBox = New-UiTextBox
    $importedBrowse = New-UiButton -Text 'Zip...' -Small
    $importedBrowse.Tag = 'Imported'
    Add-UiFormField -Table $repo -LabelText 'Imported repo / .zip' -Control $importedBox -Button $importedBrowse
    $branchBox = New-UiTextBox
    Add-UiFormField -Table $repo -LabelText 'Branch or tag' -Control $branchBox
    Add-UiHint -Table $repo -Text 'Imported source takes priority over the fork. It may be a local folder, a .zip archive, or a Git URL. Branch/tag is used for Git clones only; leave it blank for the default branch.' -Height 40

    $port = New-UiSection -Title 'Instance port' -Subtitle 'Used by the Godot editor debug server so instances can run side by side.'
    $portNumeric = New-Object System.Windows.Forms.NumericUpDown
    $portNumeric.Minimum = 1024
    $portNumeric.Maximum = 65535
    $portNumeric.Value = 7007
    $portNumeric.Font = New-UiFont -Size 10
    $portNumeric.Width = 130
    $portNumeric.Margin = New-Object System.Windows.Forms.Padding(0, 6, 10, 5)
    $autoPort = New-UiButton -Text 'Auto-detect' -Small
    Add-UiFormField -Table $port -LabelText 'Debug TCP port' -Control $portNumeric -Button $autoPort
    Add-UiHint -Table $port -Text 'Choose any free TCP port from 1024 to 65535. The auto-detect button skips ports reserved by other Godot Forge instances and ports currently in use.' -Height 36

    $safety = New-UiSection -Title 'Safety and layout' -Subtitle 'No global installs, no PATH changes, and no forced OneDrive writes.'
    $safetyNote = Add-UiHint -Table $safety -Text '' -Height 44
    $removeData = New-Object System.Windows.Forms.CheckBox
    $removeData.Text = 'Also remove this instance''s AppData folder (editor settings, caches, and user:// project data). App Home is always kept.'
    $removeData.Font = New-UiFont -Size 9
    $removeData.ForeColor = $script:ColorInk
    $removeData.AutoSize = $true
    $removeData.Margin = New-Object System.Windows.Forms.Padding(0, 4, 0, 6)
    $removeData.Checked = $false
    Add-UiRowStyle -Table $safety -Height 30
    $removeRow = $safety.RowCount - 1
    Add-UiControl -Table $safety -Control $removeData -Row $removeRow -Column 0 -ColumnSpan 3

    $sprite = New-UiSection -Title 'Agent Sprite Forge skills (optional)' -Subtitle 'Five agent skills for 2D sprites, maps and FX. Reuses this instance''s Python and Git; adds ffmpeg once.'
    $spriteCheck = New-Object System.Windows.Forms.CheckBox
    $spriteCheck.Text = 'Install the sprite and map skills, their sprite runtime, and ffmpeg (about 300 MB extra on the first install).'
    $spriteCheck.Font = New-UiFont -Size 9
    $spriteCheck.ForeColor = $script:ColorInk
    $spriteCheck.AutoSize = $true
    $spriteCheck.Margin = New-Object System.Windows.Forms.Padding(0, 4, 0, 6)
    $spriteCheck.Checked = $false
    Add-UiRowStyle -Table $sprite -Height 30
    Add-UiControl -Table $sprite -Control $spriteCheck -Row ($sprite.RowCount - 1) -Column 0 -ColumnSpan 3

    $spriteProjectBox = New-UiTextBox
    $spriteProjectBrowse = New-UiButton -Text 'Browse...' -Small
    $spriteProjectBrowse.Tag = 'SpriteProject'
    Add-UiFormField -Table $sprite -LabelText 'Sprite project folder' -Control $spriteProjectBox -Button $spriteProjectBrowse
    [void](Add-UiHint -Table $sprite -Text 'The five skills go to <folder>\.agents\skills, which DSH and other agent setups read; the folder is kept by Uninstall. Leave the option off to skip the download entirely.' -Height 44)

    $flow.Controls.Add($dest)
    $flow.Controls.Add($repo)
    $flow.Controls.Add($port)
    $flow.Controls.Add($safety)
    $flow.Controls.Add($sprite)
    $script:UiState.FormSections = @($dest, $repo, $port, $safety, $sprite)
    $script:UiState.Fields = @{
        InstallDir = $installBox
        AppHome = $appHomeBox
        AppData = $appDataBox
        Upstream = $upstreamBox
        Source = $sourceBox
        Imported = $importedBox
        Branch = $branchBox
        Port = $portNumeric
        SpriteProject = $spriteProjectBox
    }
    $script:UiState.BrowseButtons = @{
        InstallDir = $installBrowse
        AppHome = $appHomeBrowse
        AppData = $appDataBrowse
        Imported = $importedBrowse
        SpriteProject = $spriteProjectBrowse
    }
    $script:UiState.ConfigStateLabel = $configState
    $script:UiState.SourceSection = $repo
    $script:UiState.PortSection = $port
    $script:UiState.RemoveAppDataCheck = $removeData
    $script:UiState.SafetyNoteLabel = $safetyNote
    $script:UiState.SpriteSkillsSection = $sprite
    $script:UiState.SpriteSkillsCheck = $spriteCheck
    $script:UiState.ConfigFlow = $flow

    foreach ($key in @('InstallDir', 'AppHome', 'AppData', 'Imported', 'SpriteProject')) {
        $button = $script:UiState.BrowseButtons[$key]
        $button.Add_Click({ Browse-UiField -Field ([string]$this.Tag) })
    }
    $autoPort.Add_Click({ Auto-UiDetectPort })
    $spriteCheck.Add_CheckedChanged({ Update-SpriteSkillsUiState })
    $installBox.Add_Leave({ Update-UiInstallDefaults; if ($script:UiState.SelectedAction -ne 'Install') { Try-UiLoadInstance -Announce:$false | Out-Null } })
    $flow.Add_SizeChanged({ Update-UiSectionWidths })
    return $pageInfo
}

function New-ProgressPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 3 OF 5' -Title 'Install and build' -Subtitle 'The live log is copyable. A complete copy is also saved to the instance log folder.'
    $table = New-Object System.Windows.Forms.TableLayoutPanel
    $table.Dock = [System.Windows.Forms.DockStyle]::Fill
    $table.ColumnCount = 1
    $table.RowCount = 4
    $table.BackColor = $script:ColorCard
    $statusRow = New-Object System.Windows.Forms.RowStyle
    $statusRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $statusRow.Height = 118
    [void]$table.RowStyles.Add($statusRow)
    $logHeaderRow = New-Object System.Windows.Forms.RowStyle
    $logHeaderRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $logHeaderRow.Height = 38
    [void]$table.RowStyles.Add($logHeaderRow)
    $logRow = New-Object System.Windows.Forms.RowStyle
    $logRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $logRow.Height = 100
    [void]$table.RowStyles.Add($logRow)
    $noteRow = New-Object System.Windows.Forms.RowStyle
    $noteRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $noteRow.Height = 26
    [void]$table.RowStyles.Add($noteRow)

    $statusCard = New-Object System.Windows.Forms.Panel
    $statusCard.Dock = [System.Windows.Forms.DockStyle]::Fill
    $statusCard.BackColor = [Drawing.Color]::FromArgb(247, 251, 248)
    $statusCard.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 12)
    $statusCard.Add_Paint({
        param($sender, $eventArgs)
        $pen = New-Object Drawing.Pen($script:ColorBorder, 1)
        $eventArgs.Graphics.DrawRectangle($pen, 0, 0, $sender.Width - 1, $sender.Height - 1)
        $pen.Dispose()
    })
    $statusTable = New-Object System.Windows.Forms.TableLayoutPanel
    $statusTable.Dock = [System.Windows.Forms.DockStyle]::Fill
    $statusTable.ColumnCount = 2
    $statusTable.RowCount = 3
    $statusTable.BackColor = [Drawing.Color]::Transparent
    $statusTable.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 10)
    $statusCol1 = New-Object System.Windows.Forms.ColumnStyle
    $statusCol1.SizeType = [System.Windows.Forms.SizeType]::Percent
    $statusCol1.Width = 100
    [void]$statusTable.ColumnStyles.Add($statusCol1)
    $statusCol2 = New-Object System.Windows.Forms.ColumnStyle
    $statusCol2.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $statusCol2.Width = 90
    [void]$statusTable.ColumnStyles.Add($statusCol2)
    foreach ($height in @(28, 30, 26)) {
        $rowStyle = New-Object System.Windows.Forms.RowStyle
        $rowStyle.SizeType = [System.Windows.Forms.SizeType]::Absolute
        $rowStyle.Height = $height
        [void]$statusTable.RowStyles.Add($rowStyle)
    }
    $stageLabel = New-UiLabel -Text 'Ready to start' -Size 12 -Bold -Color $script:ColorInk
    $stageLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $messageLabel = New-UiLabel -Text 'Choose your settings and start the setup.' -Size 9 -Color $script:ColorMuted
    $messageLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $percentLabel = New-UiLabel -Text '0%' -Size 9 -Bold -Color $script:ColorAccent -Align 'MiddleRight'
    $percentLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $elapsedLabel = New-UiLabel -Text '' -Size 8.5 -Color $script:ColorMuted -Align 'MiddleRight'
    $elapsedLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Minimum = 0
    $progress.Maximum = 100
    $progress.Value = 0
    $progress.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
    $progress.Dock = [System.Windows.Forms.DockStyle]::Fill
    $progress.Margin = New-Object System.Windows.Forms.Padding(0, 4, 0, 2)
    $statusTable.Controls.Add($stageLabel, 0, 0)
    $statusTable.Controls.Add($percentLabel, 1, 0)
    $statusTable.Controls.Add($messageLabel, 0, 1)
    $statusTable.Controls.Add($elapsedLabel, 1, 1)
    $statusTable.Controls.Add($progress, 0, 2)
    $statusTable.SetColumnSpan($progress, 2)
    $statusCard.Controls.Add($statusTable)

    $logHeader = New-Object System.Windows.Forms.Panel
    $logHeader.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logHeader.BackColor = $script:ColorCard
    $logHeaderLayout = New-Object System.Windows.Forms.TableLayoutPanel
    $logHeaderLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logHeaderLayout.ColumnCount = 2
    $logHeaderLayout.RowCount = 1
    $logHeaderLayout.BackColor = $script:ColorCard
    $logHeaderCol1 = New-Object System.Windows.Forms.ColumnStyle
    $logHeaderCol1.SizeType = [System.Windows.Forms.SizeType]::Percent
    $logHeaderCol1.Width = 100
    [void]$logHeaderLayout.ColumnStyles.Add($logHeaderCol1)
    $logHeaderCol2 = New-Object System.Windows.Forms.ColumnStyle
    $logHeaderCol2.SizeType = [System.Windows.Forms.SizeType]::AutoSize
    [void]$logHeaderLayout.ColumnStyles.Add($logHeaderCol2)
    $logTitle = New-UiLabel -Text 'INSTALLATION LOG' -Size 8.5 -Bold -Color $script:ColorMuted
    $logTitle.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logTitle.Padding = New-Object System.Windows.Forms.Padding(2, 0, 0, 0)
    $logActions = New-Object System.Windows.Forms.FlowLayoutPanel
    $logActions.AutoSize = $true
    $logActions.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $logActions.WrapContents = $false
    $logActions.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $logActions.BackColor = $script:ColorCard
    $copyLog = New-UiButton -Text 'Copy log' -Small
    $copyLog.Width = 98
    $copyLog.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $openLog = New-UiButton -Text 'Open file' -Small
    $openLog.Width = 94
    $openLog.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    [void]$logActions.Controls.Add($copyLog)
    [void]$logActions.Controls.Add($openLog)
    $logHeaderLayout.Controls.Add($logTitle, 0, 0)
    $logHeaderLayout.Controls.Add($logActions, 1, 0)
    $logHeader.Controls.Add($logHeaderLayout)

    $logBox = New-Object System.Windows.Forms.TextBox
    $logBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logBox.Multiline = $true
    $logBox.ReadOnly = $true
    $logBox.BackColor = [Drawing.Color]::FromArgb(14, 31, 24)
    $logBox.ForeColor = [Drawing.Color]::FromArgb(216, 235, 223)
    $logBox.Font = New-Object Drawing.Font('Consolas', [single]9, [Drawing.FontStyle]::Regular)
    $logBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $logBox.WordWrap = $false
    $logBox.HideSelection = $false
    $logBox.ScrollBars = [System.Windows.Forms.ScrollBars]::Both
    $logBox.MaxLength = 0
    $logBox.Margin = New-Object System.Windows.Forms.Padding(0)

    $note = New-Object System.Windows.Forms.Panel
    $note.Dock = [System.Windows.Forms.DockStyle]::Fill
    $note.BackColor = $script:ColorCard
    $noteLabel = New-UiLabel -Text 'Full log file: (created when setup starts)' -Size 8.5 -Color $script:ColorMuted
    $noteLabel.Location = New-Object Drawing.Point(2, 5)
    $noteLabel.Size = New-Object Drawing.Size(700, 18)
    $noteLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $note.Controls.Add($noteLabel)

    $table.Controls.Add($statusCard, 0, 0)
    $table.Controls.Add($logHeader, 0, 1)
    $table.Controls.Add($logBox, 0, 2)
    $table.Controls.Add($note, 0, 3)
    $pageInfo.Body.Controls.Add($table)

    $copyLog.Add_Click({ Copy-UiLog })
    $openLog.Add_Click({ Open-UiLog })
    $context = New-Object System.Windows.Forms.ContextMenuStrip
    $itemCopy = $context.Items.Add('Copy selected text')
    $itemCopy.Add_Click({
        if ($script:UiState.LogBox.SelectedText.Length -gt 0) {
            [System.Windows.Forms.Clipboard]::SetText($script:UiState.LogBox.SelectedText)
        }
    })
    $itemCopyAll = $context.Items.Add('Copy full log')
    $itemCopyAll.Add_Click({ Copy-UiLog })
    $itemOpen = $context.Items.Add('Open log file')
    $itemOpen.Add_Click({ Open-UiLog })
    $logBox.ContextMenuStrip = $context

    $script:UiState.StageLabel = $stageLabel
    $script:UiState.MessageLabel = $messageLabel
    $script:UiState.PercentLabel = $percentLabel
    $script:UiState.ElapsedLabel = $elapsedLabel
    $script:UiState.ProgressBar = $progress
    $script:UiState.LogBox = $logBox
    $script:UiState.LogPathLabel = $noteLabel
    $script:UiState.CopyLogButton = $copyLog
    $script:UiState.OpenLogButton = $openLog
    $script:UiState.ProgressPageInfo = $pageInfo
    return $pageInfo
}

function Add-ReportRow {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$Label,
        [string]$Value = '',
        [double]$Height = 36
    )
    Add-UiRowStyle -Table $Table -Height $Height
    $row = $Table.RowCount - 1
    $name = New-UiLabel -Text $Label -Size 8.75 -Bold -Color $script:ColorMuted
    $name.Dock = [System.Windows.Forms.DockStyle]::Fill
    $name.Margin = New-Object System.Windows.Forms.Padding(0, 5, 12, 5)
    $val = New-UiLabel -Text $Value -Size 9.25 -Color $script:ColorInk
    $val.Dock = [System.Windows.Forms.DockStyle]::Fill
    $val.Margin = New-Object System.Windows.Forms.Padding(0, 5, 0, 5)
    $val.AutoEllipsis = $true
    Add-UiControl -Table $Table -Control $name -Row $row -Column 0
    Add-UiControl -Table $Table -Control $val -Row $row -Column 1
    return $val
}

function New-ReportPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 4 OF 5' -Title 'Setup report' -Subtitle 'Review what changed, where the log is, and how to recover if setup failed.'
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 2
    $layout.BackColor = $script:ColorCard
    $reportRow = New-Object System.Windows.Forms.RowStyle
    $reportRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $reportRow.Height = 100
    [void]$layout.RowStyles.Add($reportRow)
    $buttonRow = New-Object System.Windows.Forms.RowStyle
    $buttonRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $buttonRow.Height = 52
    [void]$layout.RowStyles.Add($buttonRow)

    $scroll = New-Object System.Windows.Forms.Panel
    $scroll.Dock = [System.Windows.Forms.DockStyle]::Fill
    $scroll.AutoScroll = $true
    $scroll.BackColor = $script:ColorCard

    $reportTable = New-Object System.Windows.Forms.TableLayoutPanel
    $reportTable.Dock = [System.Windows.Forms.DockStyle]::Top
    $reportTable.AutoSize = $true
    $reportTable.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $reportTable.ColumnCount = 2
    $reportTable.RowCount = 0
    $reportTable.BackColor = $script:ColorCard
    $reportTable.Padding = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    $col1 = New-Object System.Windows.Forms.ColumnStyle
    $col1.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $col1.Width = 150
    [void]$reportTable.ColumnStyles.Add($col1)
    $col2 = New-Object System.Windows.Forms.ColumnStyle
    $col2.SizeType = [System.Windows.Forms.SizeType]::Percent
    $col2.Width = 100
    [void]$reportTable.ColumnStyles.Add($col2)

    Add-UiRowStyle -Table $reportTable -Height 60
    $banner = New-Object System.Windows.Forms.Panel
    $banner.Dock = [System.Windows.Forms.DockStyle]::Fill
    $banner.BackColor = $script:ColorSoftGreen
    $banner.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 12)
    $bannerLabel = New-UiLabel -Text 'Setup result' -Size 10.5 -Bold -Color $script:ColorSuccess
    $bannerLabel.Location = New-Object Drawing.Point(14, 8)
    $bannerLabel.Size = New-Object Drawing.Size(700, 44)
    $bannerLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $bannerLabel.AutoEllipsis = $true
    $banner.Controls.Add($bannerLabel)
    Add-UiControl -Table $reportTable -Control $banner -Row 0 -Column 0 -ColumnSpan 2

    $reportValues = @{}
    $reportValues.Action = Add-ReportRow -Table $reportTable -Label 'Action'
    $reportValues.InstallDir = Add-ReportRow -Table $reportTable -Label 'Install directory'
    $reportValues.AppHome = Add-ReportRow -Table $reportTable -Label 'App Home (kept)'
    $reportValues.AppData = Add-ReportRow -Table $reportTable -Label 'AppData'
    $reportValues.Port = Add-ReportRow -Table $reportTable -Label 'Debug port'
    $reportValues.Editor = Add-ReportRow -Table $reportTable -Label 'Editor binary'
    $reportValues.Sprite = Add-ReportRow -Table $reportTable -Label 'Sprite skills'
    $reportValues.Log = Add-ReportRow -Table $reportTable -Label 'Log file'
    $reportValues.Notes = Add-ReportRow -Table $reportTable -Label 'Notes' -Height 58
    $scroll.Controls.Add($reportTable)

    $buttons = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.Dock = [System.Windows.Forms.DockStyle]::Fill
    $buttons.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $buttons.WrapContents = $false
    $buttons.BackColor = $script:ColorCard
    $buttons.Padding = New-Object System.Windows.Forms.Padding(0, 8, 0, 0)
    $openHome = New-UiButton -Text 'Open App Home' -Small
    $openInstall = New-UiButton -Text 'Open install folder' -Small
    $openLog = New-UiButton -Text 'Open log file' -Small
    $copyLog = New-UiButton -Text 'Copy log' -Small
    foreach ($btn in @($openHome, $openInstall, $openLog, $copyLog)) {
        $btn.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
        $btn.Width = 126
        [void]$buttons.Controls.Add($btn)
    }
    $copyLog.Add_Click({ Copy-UiLog })
    $openLog.Add_Click({ Open-UiLog })
    $openInstall.Add_Click({ Open-UiFolder -Which Install })
    $openHome.Add_Click({ Open-UiFolder -Which AppHome })

    $layout.Controls.Add($scroll, 0, 0)
    $layout.Controls.Add($buttons, 0, 1)
    $pageInfo.Body.Controls.Add($layout)

    $script:UiState.ReportBanner = $bannerLabel
    $script:UiState.ReportValues = $reportValues
    $script:UiState.ReportButtons = $buttons
    $script:UiState.ReportOpenInstall = $openInstall
    $script:UiState.ReportOpenHome = $openHome
    return $pageInfo
}

function New-FinishPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 5 OF 5' -Title 'Run or exit' -Subtitle 'Launch the editor when you are ready. You can close this wizard without losing the instance.'
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 7
    $layout.BackColor = $script:ColorCard
    $spacer1 = New-Object System.Windows.Forms.RowStyle
    $spacer1.SizeType = [System.Windows.Forms.SizeType]::Percent
    $spacer1.Height = 50
    [void]$layout.RowStyles.Add($spacer1)
    foreach ($spec in @(66, 42, 44, 74, 64)) {
        $style = New-Object System.Windows.Forms.RowStyle
        $style.SizeType = [System.Windows.Forms.SizeType]::Absolute
        $style.Height = $spec
        [void]$layout.RowStyles.Add($style)
    }
    $spacer2 = New-Object System.Windows.Forms.RowStyle
    $spacer2.SizeType = [System.Windows.Forms.SizeType]::Percent
    $spacer2.Height = 50
    [void]$layout.RowStyles.Add($spacer2)

    $badge = New-UiLabel -Text 'READY' -Size 34 -Bold -Color $script:ColorSuccess -Align 'MiddleCenter'
    $badge.Dock = [System.Windows.Forms.DockStyle]::Fill
    $badge.Margin = New-Object System.Windows.Forms.Padding(0)
    $title = New-UiLabel -Text 'Your isolated build is ready.' -Size 18 -Bold -Color $script:ColorInk -Align 'MiddleCenter'
    $title.Dock = [System.Windows.Forms.DockStyle]::Fill
    $message = New-UiLabel -Text '' -Size 9.5 -Color $script:ColorMuted -Align 'MiddleCenter'
    $message.Dock = [System.Windows.Forms.DockStyle]::Fill
    $details = New-UiLabel -Text '' -Size 9 -Color $script:ColorMuted -Align 'MiddleCenter'
    $details.Dock = [System.Windows.Forms.DockStyle]::Fill
    $details.Padding = New-Object System.Windows.Forms.Padding(20, 0, 20, 0)

    $buttonPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttonPanel.AutoSize = $true
    $buttonPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $buttonPanel.WrapContents = $false
    $buttonPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $buttonPanel.BackColor = $script:ColorCard
    $buttonPanel.Anchor = [System.Windows.Forms.AnchorStyles]::None
    $runButton = New-UiButton -Text 'Run' -Primary
    $runButton.Width = 190
    $runButton.Height = 48
    $runButton.Margin = New-Object System.Windows.Forms.Padding(0, 0, 12, 0)
    $exitButton = New-UiButton -Text 'Exit'
    $exitButton.Width = 150
    $exitButton.Height = 48
    $exitButton.Margin = New-Object System.Windows.Forms.Padding(0)
    [void]$buttonPanel.Controls.Add($runButton)
    [void]$buttonPanel.Controls.Add($exitButton)

    $layout.Controls.Add($badge, 0, 1)
    $layout.Controls.Add($title, 0, 2)
    $layout.Controls.Add($message, 0, 3)
    $layout.Controls.Add($details, 0, 4)
    $layout.Controls.Add($buttonPanel, 0, 5)
    $pageInfo.Body.Controls.Add($layout)

    $runButton.Add_Click({ Run-UiInstance })
    $exitButton.Add_Click({ Close-UiForm })
    $script:UiState.FinishBadge = $badge
    $script:UiState.FinishTitle = $title
    $script:UiState.FinishMessage = $message
    $script:UiState.FinishDetails = $details
    $script:UiState.FinishRun = $runButton
    $script:UiState.FinishExit = $exitButton
    return $pageInfo
}

function Update-UiSectionWidths {
    $flow = $script:UiState.ConfigFlow
    if ($null -eq $flow) { return }
    $width = [Math]::Max(520, $flow.ClientSize.Width - 26)
    foreach ($section in @($script:UiState.FormSections)) {
        if ($null -ne $section) {
            $section.MinimumSize = New-Object Drawing.Size($width, 0)
            $section.MaximumSize = New-Object Drawing.Size($width, 0)
            $section.Width = $width
        }
    }
}

function Set-UiAction {
    param([string]$Action)

    if ($script:UiState.UpdatingAction) { return }
    if ($Action -notin @('Install', 'Repair', 'Uninstall')) { return }
    $script:UiState.UpdatingAction = $true
    try {
        $script:UiState.SelectedAction = $Action
        foreach ($key in $script:UiState.ActionRadios.Keys) {
            $script:UiState.ActionRadios[$key].Checked = ($key -eq $Action)
            $script:UiState.ActionCards[$key].Invalidate()
        }
        Update-UiActionMode
        Update-UiFooter
    }
    finally {
        $script:UiState.UpdatingAction = $false
    }
}

function Update-SpriteSkillsUiState {
    $state = $script:UiState
    if ($null -eq $state -or $null -eq $state.SpriteSkillsCheck) { return }
    if ($null -eq $state.Fields -or -not $state.Fields.ContainsKey('SpriteProject')) { return }
    $enabled = [bool]$state.SpriteSkillsCheck.Checked
    $box = $state.Fields['SpriteProject']
    $box.ReadOnly = -not $enabled
    $box.BackColor = if ($enabled) { [Drawing.Color]::White } else { $script:ColorFieldLocked }
    if ($state.BrowseButtons.ContainsKey('SpriteProject')) {
        $state.BrowseButtons['SpriteProject'].Enabled = $enabled
    }
}

function Update-UiActionMode {
    if ($null -eq $script:UiState.Fields -or $script:UiState.Fields.Count -eq 0) { return }
    $action = $script:UiState.SelectedAction
    $fields = $script:UiState.Fields
    $browse = $script:UiState.BrowseButtons

    $fields.InstallDir.ReadOnly = $false
    $fields.InstallDir.BackColor = [Drawing.Color]::White
    $browse.InstallDir.Enabled = $true

    $modify = ($action -ne 'Install')
    foreach ($key in @('AppHome', 'AppData')) {
        $fields[$key].ReadOnly = $modify
        $fields[$key].BackColor = if ($modify) { $script:ColorFieldLocked } else { [Drawing.Color]::White }
        $browse[$key].Enabled = -not $modify
    }

    $script:UiState.SourceSection.Visible = ($action -eq 'Install')
    $script:UiState.PortSection.Visible = ($action -ne 'Uninstall')
    $script:UiState.RemoveAppDataCheck.Visible = ($action -eq 'Uninstall')
    if ($null -ne $script:UiState.SpriteSkillsSection) {
        $script:UiState.SpriteSkillsSection.Visible = ($action -ne 'Uninstall')
        if ($action -ne 'Uninstall') { Update-SpriteSkillsUiState }
    }
    $fields['Port'].Enabled = ($action -ne 'Uninstall')

    if ($script:UiState.ProgressPageInfo) {
        switch ($action) {
            'Install' {
                $script:UiState.StepTitles[2].Text = 'Install and build'
                $script:UiState.StepSubtitles[2].Text = 'Clone, toolchain, compile'
                $script:UiState.ProgressPageInfo.TitleLabel.Text = 'Install and build'
                $script:UiState.ProgressPageInfo.SubtitleLabel.Text = 'The live log is copyable. A complete copy is also saved to the instance log folder.'
            }
            'Repair' {
                $script:UiState.StepTitles[2].Text = 'Repair and rebuild'
                $script:UiState.StepSubtitles[2].Text = 'Reinstall and compile'
                $script:UiState.ProgressPageInfo.TitleLabel.Text = 'Repair and rebuild'
                $script:UiState.ProgressPageInfo.SubtitleLabel.Text = 'App Home assets are preserved while the source and portable toolchain are replaced.'
            }
            'Uninstall' {
                $script:UiState.StepTitles[2].Text = 'Remove and clean'
                $script:UiState.StepSubtitles[2].Text = 'Delete managed files'
                $script:UiState.ProgressPageInfo.TitleLabel.Text = 'Remove and clean'
                $script:UiState.ProgressPageInfo.SubtitleLabel.Text = 'The checkout, dependencies, and launchers are removed. App Home projects are preserved.'
            }
        }
        Update-UiStepIndicators
    }

    switch ($action) {
        'Install' {
            $script:UiState.SafetyNoteLabel.Text = 'Dependencies are downloaded into the install directory only. No global packages, PATH entries, services, or shortcuts are created. App Home projects are separate from the build.'
            $script:UiState.ConfigStateLabel.Text = 'New instance. All paths must be empty or dedicated to this instance.'
            $script:UiState.ConfigStateLabel.ForeColor = $script:ColorMuted
        }
        'Repair' {
            $script:UiState.SafetyNoteLabel.Text = 'Repair removes the managed checkout and portable toolchain, then downloads and rebuilds them. Recovery launchers and the App Home are left untouched.'
            if ($null -ne $script:UiState.LoadedConfig) {
                $script:UiState.ConfigStateLabel.Text = "Loaded saved instance: $([string](Get-Prop $script:UiState.LoadedConfig 'instanceName' ''))"
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorSuccess
            }
            else {
                $script:UiState.ConfigStateLabel.Text = 'Choose the existing install folder. Its instance.json will be loaded.'
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorWarning
            }
        }
        'Uninstall' {
            $script:UiState.SafetyNoteLabel.Text = 'Uninstall removes only installer-managed content and optionally this instance''s AppData. The App Home and its projects/assets are always kept. Unknown files left in the install folder are preserved.'
            if ($null -ne $script:UiState.LoadedConfig) {
                $script:UiState.ConfigStateLabel.Text = "Loaded saved instance: $([string](Get-Prop $script:UiState.LoadedConfig 'instanceName' ''))"
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorSuccess
            }
            else {
                $script:UiState.ConfigStateLabel.Text = 'Choose the existing install folder. Its instance.json will be loaded.'
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorWarning
            }
        }
    }
}

function Set-UiDefaults {
    param([object]$Config)

    $fields = $script:UiState.Fields
    $fields.InstallDir.Text = [string](Get-Prop $Config 'installDir' '')
    $fields.AppHome.Text = [string](Get-Prop $Config 'appHome' '')
    $fields.AppData.Text = [string](Get-Prop $Config 'appData' '')
    $fields.Upstream.Text = [string](Get-Prop $Config 'upstreamUrl' '')
    $fields.Source.Text = [string](Get-Prop $Config 'sourceUrl' '')
    $fields.Imported.Text = [string](Get-Prop $Config 'importedSource' '')
    $fields.Branch.Text = [string](Get-Prop $Config 'branch' '')
    try {
        $fields.Port.Value = [Math]::Max($fields.Port.Minimum, [Math]::Min($fields.Port.Maximum, [decimal](Get-Prop $Config 'port' 7007)))
    }
    catch { }
    if ($null -ne $script:UiState.SpriteSkillsCheck) {
        $script:UiState.SpriteSkillsCheck.Checked = [bool](Get-Prop $Config 'spriteSkills' $false)
        if ($fields.ContainsKey('SpriteProject')) {
            $fields['SpriteProject'].Text = [string](Get-Prop $Config 'spriteProject' '')
        }
        Update-SpriteSkillsUiState
    }
    $script:UiState.InstallDefaults = [pscustomobject]@{
        InstallDir = [string](Get-Prop $Config 'installDir' '')
        AppHome = [string](Get-Prop $Config 'appHome' '')
        AppData = [string](Get-Prop $Config 'appData' '')
    }
    $script:UiState.LoadedConfig = $null
}

function Update-UiInstallDefaults {
    if ($script:UiState.SelectedAction -ne 'Install') { return }
    $fields = $script:UiState.Fields
    $previous = $script:UiState.InstallDefaults
    if ($null -eq $previous) { return }
    $newInstall = Get-CanonicalPath $fields.InstallDir.Text
    if ([string]::IsNullOrEmpty($newInstall)) { return }
    $oldName = Get-InstanceNameFromPath $previous.InstallDir
    $newName = Get-InstanceNameFromPath $newInstall

    $appHomeText = Get-CanonicalPath $fields.AppHome.Text
    if ([string]::IsNullOrEmpty($appHomeText) -or (Test-SamePath $appHomeText $previous.AppHome)) {
        $fields.AppHome.Text = Join-Path $env:USERPROFILE $newName
    }
    $appDataText = Get-CanonicalPath $fields.AppData.Text
    if ([string]::IsNullOrEmpty($appDataText) -or (Test-SamePath $appDataText $previous.AppData)) {
        $fields.AppData.Text = Join-Path (Join-Path $env:LOCALAPPDATA 'Godot') $newName
    }
    $script:UiState.InstallDefaults = [pscustomobject]@{
        InstallDir = $newInstall
        AppHome = Get-CanonicalPath $fields.AppHome.Text
        AppData = Get-CanonicalPath $fields.AppData.Text
    }

    # Keep the sprite project under the App Home unless it was pointed somewhere else.
    $appHomeNow = Get-CanonicalPath $fields.AppHome.Text
    if ($appHomeNow -and $fields.ContainsKey('SpriteProject')) {
        $oldDefault = if ($previous.AppHome) { Join-Path $previous.AppHome $script:SpriteSkillsProjectName } else { '' }
        $spriteText = Get-CanonicalPath $fields.SpriteProject.Text
        if ([string]::IsNullOrEmpty($spriteText) -or ($oldDefault -and (Test-SamePath $spriteText $oldDefault))) {
            $fields.SpriteProject.Text = Join-Path $appHomeNow $script:SpriteSkillsProjectName
        }
    }
}

function Set-UiProgress {
    param(
        [int]$Percent,
        [string]$Stage,
        [string]$Message = ''
    )
    $state = $script:UiState
    if ($null -ne $state.ProgressBar) {
        $state.ProgressBar.Value = [Math]::Max(0, [Math]::Min(100, $Percent))
    }
    if ($Stage) { $state.StageLabel.Text = $Stage }
    if ($Message) { $state.MessageLabel.Text = $Message }
    $state.PercentLabel.Text = "$([Math]::Max(0, [Math]::Min(100, $Percent)))%"
}

function Set-UiStageColor {
    param([Drawing.Color]$Color)
    $script:UiState.StageLabel.ForeColor = $Color
}

function Update-UiStepIndicators {
    $current = $script:UiState.CurrentPage
    for ($i = 0; $i -lt 5; $i++) {
        $active = ($i -eq $current)
        $completed = ($i -lt $current)
        $number = $script:UiState.StepNumbers[$i]
        $title = $script:UiState.StepTitles[$i]
        $sub = $script:UiState.StepSubtitles[$i]
        if ($active) {
            $number.BackColor = $script:ColorAccent
            $number.ForeColor = [Drawing.Color]::White
            $title.ForeColor = [Drawing.Color]::White
            $sub.ForeColor = $script:ColorSidebarMuted
        }
        elseif ($completed) {
            $number.BackColor = [Drawing.Color]::FromArgb(30, 79, 56)
            $number.ForeColor = [Drawing.Color]::FromArgb(186, 219, 200)
            $title.ForeColor = [Drawing.Color]::FromArgb(214, 233, 221)
            $sub.ForeColor = [Drawing.Color]::FromArgb(120, 155, 136)
        }
        else {
            $number.BackColor = [Drawing.Color]::FromArgb(25, 61, 45)
            $number.ForeColor = $script:ColorSidebarMuted
            $title.ForeColor = $script:ColorSidebarMuted
            $sub.ForeColor = [Drawing.Color]::FromArgb(104, 138, 120)
        }
        if ($number.Controls.Count -gt 0) {
            $number.Controls[0].ForeColor = $number.ForeColor
        }
    }
}

function Set-UiPage {
    param([int]$Index)

    if ($Index -lt 0 -or $Index -ge $script:UiState.Pages.Count) { return }
    $script:UiState.CurrentPage = $Index
    for ($i = 0; $i -lt $script:UiState.Pages.Count; $i++) {
        $script:UiState.Pages[$i].Visible = ($i -eq $Index)
    }
    if ($Index -eq 1) {
        Update-UiActionMode
        Update-UiSectionWidths
    }
    if ($Index -eq 3) { Populate-UiReport }
    if ($Index -eq 4) { Populate-UiFinish }
    Update-UiStepIndicators
    Update-UiFooter
}

function Update-UiFooter {
    $state = $script:UiState
    $page = $state.CurrentPage
    $back = $state.BtnBack
    $next = $state.BtnNext
    $cancel = $state.BtnCancel
    $hint = $state.FooterHint
    foreach ($button in @($back, $next, $cancel)) {
        $button.Visible = $true
        $button.Enabled = $true
    }
    $hint.Text = ''

    if ($page -eq 0) {
        $back.Visible = $false
        $next.Visible = $true
        $next.Text = 'Continue'
        $cancel.Text = 'Cancel'
        $hint.Text = 'Everything is installed only in the paths you choose.'
    }
    elseif ($page -eq 1) {
        $back.Visible = $true
        $next.Visible = $true
        $cancel.Visible = $true
        $cancel.Text = 'Cancel'
        switch ($state.SelectedAction) {
            'Install' { $next.Text = 'Install now' }
            'Repair' { $next.Text = 'Repair now' }
            'Uninstall' { $next.Text = 'Uninstall now' }
        }
        $hint.Text = 'A fresh build commonly takes 30-90 minutes. Logs stream on the next page.'
    }
    elseif ($page -eq 2) {
        if ($state.WorkerBusy) {
            $next.Visible = $false
            $back.Visible = $false
            $cancel.Visible = $true
            $cancel.Text = 'Cancel setup'
            $hint.Text = 'Setup is running. The live log is copyable and saved to disk.'
        }
        elseif ($state.WorkerCompleted) {
            $back.Visible = -not $state.WorkerSuccess
            $back.Text = 'Settings'
            $next.Visible = $true
            $next.Text = if ($state.WorkerSuccess) { 'Continue' } else { 'View report' }
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
            $hint.Text = if ($state.WorkerSuccess) { 'Setup completed successfully.' } else { 'Setup did not complete. The log is retained for troubleshooting.' }
        }
        else {
            $next.Visible = $false
            $back.Visible = $false
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
        }
    }
    elseif ($page -eq 3) {
        if ($state.WorkerSuccess) {
            $back.Visible = $false
            $next.Visible = $true
            $next.Text = 'Finish'
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
            $hint.Text = 'The report can be revisited from the log file.'
        }
        else {
            $back.Visible = $true
            $back.Text = 'Settings'
            $next.Visible = $false
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
            $hint.Text = 'Use Settings to retry with a different path or source.'
        }
    }
    else {
        foreach ($button in @($back, $next, $cancel)) { $button.Visible = $false }
    }
}

function New-InstallerUi {
    Initialize-UiTheme
    $state = $script:UiState
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Godot Forge - Source Installer'
    $workingArea = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $clientWidth = [Math]::Max(980, [Math]::Min(1140, $workingArea.Width - 40))
    $clientHeight = [Math]::Max(640, [Math]::Min(820, $workingArea.Height - 60))
    $form.ClientSize = New-Object Drawing.Size($clientWidth, $clientHeight)
    $form.MinimumSize = New-Object Drawing.Size([Math]::Min(1000, $clientWidth + 16), [Math]::Min(700, $clientHeight + 39))
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.BackColor = $script:ColorBg
    $form.Font = New-UiFont -Size 9.75
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
    $form.MaximizeBox = $true
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::Sizable
    $form.Icon = [System.Drawing.SystemIcons]::Application
    $state.Form = $form

    $root = New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock = [System.Windows.Forms.DockStyle]::Fill
    $root.ColumnCount = 1
    $root.RowCount = 3
    $root.BackColor = $script:ColorBg
    $headerRow = New-Object System.Windows.Forms.RowStyle
    $headerRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $headerRow.Height = 88
    [void]$root.RowStyles.Add($headerRow)
    $middleRow = New-Object System.Windows.Forms.RowStyle
    $middleRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $middleRow.Height = 100
    [void]$root.RowStyles.Add($middleRow)
    $footerRow = New-Object System.Windows.Forms.RowStyle
    $footerRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $footerRow.Height = 76
    [void]$root.RowStyles.Add($footerRow)

    $header = New-Object System.Windows.Forms.TableLayoutPanel
    $header.Dock = [System.Windows.Forms.DockStyle]::Fill
    $header.ColumnCount = 2
    $header.RowCount = 1
    $header.BackColor = [Drawing.Color]::White
    $headerAccentCol = New-Object System.Windows.Forms.ColumnStyle
    $headerAccentCol.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $headerAccentCol.Width = 6
    [void]$header.ColumnStyles.Add($headerAccentCol)
    $headerFillCol = New-Object System.Windows.Forms.ColumnStyle
    $headerFillCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $headerFillCol.Width = 100
    [void]$header.ColumnStyles.Add($headerFillCol)
    $accent = New-Object System.Windows.Forms.Panel
    $accent.Dock = [System.Windows.Forms.DockStyle]::Fill
    $accent.BackColor = $script:ColorAccent
    $headerContent = New-Object System.Windows.Forms.TableLayoutPanel
    $headerContent.Dock = [System.Windows.Forms.DockStyle]::Fill
    $headerContent.ColumnCount = 2
    $headerContent.RowCount = 1
    $headerContent.BackColor = [Drawing.Color]::White
    $headerTextCol = New-Object System.Windows.Forms.ColumnStyle
    $headerTextCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $headerTextCol.Width = 100
    [void]$headerContent.ColumnStyles.Add($headerTextCol)
    $headerVersionCol = New-Object System.Windows.Forms.ColumnStyle
    $headerVersionCol.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $headerVersionCol.Width = 180
    [void]$headerContent.ColumnStyles.Add($headerVersionCol)
    $headerText = New-Object System.Windows.Forms.Panel
    $headerText.Dock = [System.Windows.Forms.DockStyle]::Fill
    $headerText.Padding = New-Object System.Windows.Forms.Padding(22, 10, 0, 6)
    $title = New-UiLabel -Text 'Godot Forge' -Size 20 -Bold -Color $script:ColorInk
    $title.Dock = [System.Windows.Forms.DockStyle]::Top
    $title.Height = 38
    $subtitle = New-UiLabel -Text 'Isolated source installer for Godot forks' -Size 9.25 -Color $script:ColorMuted
    $subtitle.Dock = [System.Windows.Forms.DockStyle]::Top
    $subtitle.Height = 24
    $headerText.Controls.Add($subtitle)
    $headerText.Controls.Add($title)
    $version = New-UiLabel -Text ("v{0}  |  Windows" -f $script:InstallerVersion) -Size 8.5 -Color $script:ColorMuted -Align 'MiddleRight'
    $version.Dock = [System.Windows.Forms.DockStyle]::Fill
    $version.Padding = New-Object System.Windows.Forms.Padding(0, 0, 26, 0)
    $headerContent.Controls.Add($headerText, 0, 0)
    $headerContent.Controls.Add($version, 1, 0)
    $header.Controls.Add($accent, 0, 0)
    $header.Controls.Add($headerContent, 1, 0)

    $middle = New-Object System.Windows.Forms.TableLayoutPanel
    $middle.Dock = [System.Windows.Forms.DockStyle]::Fill
    $middle.ColumnCount = 2
    $middle.RowCount = 1
    $middle.BackColor = $script:ColorBg
    $sideCol = New-Object System.Windows.Forms.ColumnStyle
    $sideCol.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $sideCol.Width = 252
    [void]$middle.ColumnStyles.Add($sideCol)
    $contentCol = New-Object System.Windows.Forms.ColumnStyle
    $contentCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $contentCol.Width = 100
    [void]$middle.ColumnStyles.Add($contentCol)

    $sidebar = New-Object System.Windows.Forms.Panel
    $sidebar.Dock = [System.Windows.Forms.DockStyle]::Fill
    $sidebar.BackColor = $script:ColorSidebar
    $sidebar.Padding = New-Object System.Windows.Forms.Padding(24, 24, 18, 20)
    $wizardLabel = New-UiLabel -Text 'SETUP WIZARD' -Size 8.25 -Bold -Color $script:ColorSidebarMuted
    $wizardLabel.Location = New-Object Drawing.Point(24, 24)
    $wizardLabel.Size = New-Object Drawing.Size(200, 18)
    $sidebar.Controls.Add($wizardLabel)
    $steps = @(
        @{ Title = 'Action'; Sub = 'Install, repair, or remove' },
        @{ Title = 'Configuration'; Sub = 'Paths, sources, and port' },
        @{ Title = 'Install and build'; Sub = 'Clone, toolchain, compile' },
        @{ Title = 'Report'; Sub = 'Summary and logs' },
        @{ Title = 'Finish'; Sub = 'Run or exit' }
    )
    for ($i = 0; $i -lt $steps.Count; $i++) {
        $top = 62 + ($i * 86)
        $numberPanel = New-Object System.Windows.Forms.Panel
        $numberPanel.Size = New-Object Drawing.Size(28, 28)
        $numberPanel.Location = New-Object Drawing.Point(24, $top)
        $numberPanel.BackColor = [Drawing.Color]::FromArgb(25, 61, 45)
        $numberLabel = New-UiLabel -Text ([string]($i + 1)) -Size 9.25 -Bold -Color $script:ColorSidebarMuted -Align 'MiddleCenter'
        $numberLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $numberPanel.Controls.Add($numberLabel)
        $stepTitle = New-UiLabel -Text $steps[$i].Title -Size 10.25 -Bold -Color $script:ColorSidebarMuted
        $stepTitle.Location = New-Object Drawing.Point(62, ($top - 2))
        $stepTitle.Size = New-Object Drawing.Size(170, 22)
        $stepSub = New-UiLabel -Text $steps[$i].Sub -Size 8.25 -Color ([Drawing.Color]::FromArgb(104, 138, 120))
        $stepSub.Location = New-Object Drawing.Point(62, ($top + 21))
        $stepSub.Size = New-Object Drawing.Size(170, 34)
        $sidebar.Controls.Add($numberPanel)
        $sidebar.Controls.Add($stepTitle)
        $sidebar.Controls.Add($stepSub)
        $state.StepNumbers += $numberPanel
        $state.StepTitles += $stepTitle
        $state.StepSubtitles += $stepSub
    }
    $sideFooter = New-UiLabel -Text "Local dependencies only.`r`nNo admin rights required.`r`nNo OneDrive writes." -Size 8.25 -Color $script:ColorSidebarMuted
    $sideFooter.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $sideFooter.Height = 76
    $sideFooter.Padding = New-Object System.Windows.Forms.Padding(0, 0, 0, 6)
    $sidebar.Controls.Add($sideFooter)

    $content = New-Object System.Windows.Forms.Panel
    $content.Dock = [System.Windows.Forms.DockStyle]::Fill
    $content.BackColor = $script:ColorBg
    $content.Padding = New-Object System.Windows.Forms.Padding(26, 20, 26, 12)
    $pageHost = New-Object System.Windows.Forms.Panel
    $pageHost.Dock = [System.Windows.Forms.DockStyle]::Fill
    $pageHost.BackColor = $script:ColorBg
    $content.Controls.Add($pageHost)
    $state.PageHost = $pageHost

    $middle.Controls.Add($sidebar, 0, 0)
    $middle.Controls.Add($content, 1, 0)

    $footer = New-Object System.Windows.Forms.Panel
    $footer.Dock = [System.Windows.Forms.DockStyle]::Fill
    $footer.BackColor = $script:ColorBg
    $footer.Padding = New-Object System.Windows.Forms.Padding(26, 9, 26, 14)
    $footerLayout = New-Object System.Windows.Forms.TableLayoutPanel
    $footerLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $footerLayout.ColumnCount = 2
    $footerLayout.RowCount = 1
    $footerLayout.BackColor = $script:ColorBg
    $hintCol = New-Object System.Windows.Forms.ColumnStyle
    $hintCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $hintCol.Width = 100
    [void]$footerLayout.ColumnStyles.Add($hintCol)
    $buttonsCol = New-Object System.Windows.Forms.ColumnStyle
    $buttonsCol.SizeType = [System.Windows.Forms.SizeType]::AutoSize
    [void]$footerLayout.ColumnStyles.Add($buttonsCol)
    $hint = New-UiLabel -Text '' -Size 8.75 -Color $script:ColorMuted
    $hint.Dock = [System.Windows.Forms.DockStyle]::Fill
    $hint.Padding = New-Object System.Windows.Forms.Padding(0, 8, 12, 0)
    $footerButtons = New-Object System.Windows.Forms.FlowLayoutPanel
    $footerButtons.AutoSize = $true
    $footerButtons.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $footerButtons.WrapContents = $false
    $footerButtons.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $footerButtons.Anchor = [System.Windows.Forms.AnchorStyles]::Right
    $btnNext = New-UiButton -Text 'Continue' -Primary
    $btnNext.Width = 154
    $btnNext.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $btnCancel = New-UiButton -Text 'Cancel'
    $btnCancel.Width = 100
    $btnCancel.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $btnBack = New-UiButton -Text 'Back'
    $btnBack.Width = 90
    $btnBack.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    [void]$footerButtons.Controls.Add($btnNext)
    [void]$footerButtons.Controls.Add($btnCancel)
    [void]$footerButtons.Controls.Add($btnBack)
    $footerLayout.Controls.Add($hint, 0, 0)
    $footerLayout.Controls.Add($footerButtons, 1, 0)
    $footer.Controls.Add($footerLayout)

    $root.Controls.Add($header, 0, 0)
    $root.Controls.Add($middle, 0, 1)
    $root.Controls.Add($footer, 0, 2)
    $form.Controls.Add($root)

    $state.BtnNext = $btnNext
    $state.BtnCancel = $btnCancel
    $state.BtnBack = $btnBack
    $state.FooterHint = $hint

    $actionPage = New-ActionPage
    $configPage = New-ConfigPage
    $progressPage = New-ProgressPage
    $reportPage = New-ReportPage
    $finishPage = New-FinishPage
    foreach ($info in @($actionPage, $configPage, $progressPage, $reportPage, $finishPage)) {
        $state.Pages += $info.Page
        $pageHost.Controls.Add($info.Page)
    }

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 300
    $timer.Add_Tick({ Update-UiSetupTick })
    $state.Timer = $timer

    $btnNext.Add_Click({ Invoke-UiNext })
    $btnBack.Add_Click({ Invoke-UiBack })
    $btnCancel.Add_Click({ Invoke-UiCancel })
    $form.Add_FormClosing({ param($sender, $eventArgs) Invoke-UiFormClosing -EventArgs $eventArgs })
    $form.Add_FormClosed({ Close-UiRuntime })
    $form.Add_Shown({ try { $script:UiState.BtnNext.Focus() | Out-Null } catch { } })

    $defaults = New-DefaultConfiguration
    Set-UiDefaults -Config $defaults
    Set-UiAction -Action 'Install'
    Set-UiPage -Index 0
    return $form
}

function Apply-UiStartupContext {
    $action = [string]$env:GODOT_FORGE_ACTION
    $configPath = [string]$env:GODOT_FORGE_CONFIG
    if ($action -notin @('Repair', 'Uninstall', 'Install')) { return }
    if ([string]::IsNullOrWhiteSpace($configPath) -or -not (Test-Path -LiteralPath $configPath -PathType Leaf)) { return }

    $config = Read-JsonFile $configPath
    if ($null -eq $config) { return }
    $script:UiState.FromWrapper = $true
    $script:UiState.Fields.InstallDir.Text = [string](Get-Prop $config 'installDir' '')
    Set-UiAction -Action $action
    if ($action -ne 'Install') {
        $loaded = Try-UiLoadInstance -Announce:$false
        if (-not $loaded) { return }
    }
    else {
        Set-UiDefaults -Config $config
    }
    Set-UiPage -Index 1
}

function Try-UiLoadInstance {
    param([switch]$Announce)

    $state = $script:UiState
    $root = Get-CanonicalPath $state.Fields.InstallDir.Text
    if ([string]::IsNullOrEmpty($root)) {
        if ($Announce) { Show-UiError 'Choose the existing install folder first.' }
        return $false
    }
    $config = Read-InstanceConfiguration $root
    if ($null -eq $config) {
        $state.LoadedConfig = $null
        $state.ConfigStateLabel.Text = 'No managed instance was found at this path. Choose the folder containing instance.json.'
        $state.ConfigStateLabel.ForeColor = $script:ColorWarning
        if ($Announce) { Show-UiError "No managed Godot Forge instance was found in:`r`n$root`r`n`r`nChoose the folder containing instance.json." }
        return $false
    }

    $state.LoadedConfig = $config
    $state.Fields.InstallDir.Text = [string](Get-Prop $config 'installDir' $root)
    $state.Fields.AppHome.Text = [string](Get-Prop $config 'appHome' '')
    $state.Fields.AppData.Text = [string](Get-Prop $config 'appData' '')
    $state.Fields.Upstream.Text = [string](Get-Prop $config 'upstreamUrl' '')
    $state.Fields.Source.Text = [string](Get-Prop $config 'sourceUrl' '')
    $state.Fields.Imported.Text = [string](Get-Prop $config 'importedSource' '')
    $state.Fields.Branch.Text = [string](Get-Prop $config 'branch' '')
    try {
        $port = [int](Get-Prop $config 'port' 7007)
        $state.Fields.Port.Value = [Math]::Max([int]$state.Fields.Port.Minimum, [Math]::Min([int]$state.Fields.Port.Maximum, $port))
    }
    catch { }
    $state.ConfigStateLabel.Text = "Loaded instance '$([string](Get-Prop $config 'instanceName' ''))' from $root"
    $state.ConfigStateLabel.ForeColor = $script:ColorSuccess
    if ($null -ne $state.SpriteSkillsCheck) {
        $state.SpriteSkillsCheck.Checked = [bool](Get-Prop $config 'spriteSkills' $false)
        $state.Fields.SpriteProject.Text = [string](Get-Prop $config 'spriteProject' '')
        Update-SpriteSkillsUiState
    }
    return $true
}

function Build-UiConfiguration {
    param(
        [ValidateSet('Install', 'Repair', 'Uninstall')]
        [string]$Action
    )

    $state = $script:UiState
    $fields = $state.Fields
    $base = $state.LoadedConfig
    $install = Get-CanonicalPath $fields.InstallDir.Text
    if ($Action -eq 'Install' -or $null -eq $base) {
        $config = [ordered]@{
            managedBy = $script:AppName
            schema = $script:SchemaVersion
            action = $Action
            instanceName = Get-InstanceNameFromPath $install
            installDir = $install
            appHome = Get-CanonicalPath $fields.AppHome.Text
            appData = Get-CanonicalPath $fields.AppData.Text
            port = [int]$fields.Port.Value
            sourceUrl = $fields.Source.Text.Trim()
            upstreamUrl = $fields.Upstream.Text.Trim()
            importedSource = $fields.Imported.Text.Trim()
            branch = $fields.Branch.Text.Trim()
            spriteSkills = [bool]$state.SpriteSkillsCheck.Checked
            spriteProject = Get-CanonicalPath $fields.SpriteProject.Text
            installerSelf = [string]$env:GODOT_FORGE_SELF
            status = 'Planned'
            createdAt = Get-IsoNow
            updatedAt = Get-IsoNow
        }
        if ($Action -eq 'Install') {
            $config.removeAppData = $false
        }
        else {
            $config.installDir = [string](Get-Prop $base 'installDir' $install)
            $config.appHome = [string](Get-Prop $base 'appHome' '')
            $config.appData = [string](Get-Prop $base 'appData' '')
            $config.instanceName = [string](Get-Prop $base 'instanceName' (Get-InstanceNameFromPath $config.installDir))
            $config.sourceUrl = [string](Get-Prop $base 'sourceUrl' '')
            $config.upstreamUrl = [string](Get-Prop $base 'upstreamUrl' '')
            $config.importedSource = [string](Get-Prop $base 'importedSource' '')
            $config.branch = [string](Get-Prop $base 'branch' '')
            $config.createdAt = [string](Get-Prop $base 'createdAt' (Get-IsoNow))
        }
    }
    else {
        $config = [ordered]@{
            managedBy = $script:AppName
            schema = $script:SchemaVersion
            action = $Action
            instanceName = [string](Get-Prop $base 'instanceName' (Get-InstanceNameFromPath $install))
            installDir = [string](Get-Prop $base 'installDir' $install)
            appHome = [string](Get-Prop $base 'appHome' '')
            appData = [string](Get-Prop $base 'appData' '')
            port = [int]$fields.Port.Value
            sourceUrl = [string](Get-Prop $base 'sourceUrl' '')
            upstreamUrl = [string](Get-Prop $base 'upstreamUrl' '')
            importedSource = [string](Get-Prop $base 'importedSource' '')
            branch = [string](Get-Prop $base 'branch' '')
            spriteSkills = [bool]$state.SpriteSkillsCheck.Checked
            spriteProject = Get-CanonicalPath $fields.SpriteProject.Text
            installerSelf = [string]$env:GODOT_FORGE_SELF
            status = 'Planned'
            createdAt = [string](Get-Prop $base 'createdAt' (Get-IsoNow))
            updatedAt = Get-IsoNow
        }
    }
    $config.action = $Action
    if ($Action -eq 'Uninstall') {
        $config.removeAppData = [bool]$state.RemoveAppDataCheck.Checked
    }
    if ($Action -eq 'Repair') {
        $config.removeAppData = $false
    }
    if ([string]::IsNullOrEmpty([string]$config.installerSelf)) {
        $config.installerSelf = [string]$script:EngineScriptPath
    }
    return [pscustomobject]$config
}

function Show-UiWarningList {
    param(
        [string]$Title,
        [string[]]$Warnings
    )
    $text = ($Warnings -join "`r`n`r`n")
    return [System.Windows.Forms.MessageBox]::Show(
        $script:UiState.Form,
        $text,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    )
}

function Start-UiAction {
    $state = $script:UiState
    if ($state.WorkerBusy) { return }
    $action = $state.SelectedAction

    $base = $null
    if ($action -ne 'Install') {
        if ($null -eq $state.LoadedConfig -or -not (Test-SamePath ([string](Get-Prop $state.LoadedConfig 'installDir' '')) $state.Fields.InstallDir.Text)) {
            if (-not (Try-UiLoadInstance -Announce:$true)) { return }
        }
        $base = $state.LoadedConfig
        if ($null -eq $base) { return }
    }

    $config = Build-UiConfiguration -Action $action
    if ($action -ne 'Install' -and $null -ne $base) {
        $config.installDir = [string](Get-Prop $base 'installDir' $config.installDir)
        $config.appHome = [string](Get-Prop $base 'appHome' $config.appHome)
        $config.appData = [string](Get-Prop $base 'appData' $config.appData)
    }

    $validation = Test-InstallerConfiguration -Config $config -Action $action
    if ($validation.Errors.Count -gt 0) {
        Show-UiError ("Please fix the following before continuing:`r`n`r`n" + (($validation.Errors | ForEach-Object { "- $_" }) -join "`r`n"))
        return
    }
    if ($validation.Warnings.Count -gt 0) {
        $answer = Show-UiWarningList -Title 'Continue with warnings?' -Warnings $validation.Warnings
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }

    if ($action -eq 'Uninstall') {
        $text = "Remove this Godot Forge instance?`r`n`r`nInstall directory:`r`n$($config.installDir)`r`n`r`nApp Home (KEPT):`r`n$($config.appHome)`r`n`r`nAppData: $($config.appData)`r`nRemove AppData: $([bool]$config.removeAppData)`r`n`r`nThe checkout, portable toolchain, launchers, and instance metadata will be removed. App Home projects/assets are always kept."
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form, $text, 'Confirm uninstall',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }
    elseif ($action -eq 'Repair') {
        $text = "Repair this instance?`r`n`r`nThe managed checkout, portable toolchain, and generated launchers will be removed and downloaded again, then the editor will be rebuilt.`r`n`r`nApp Home (preserved):`r`n$($config.appHome)`r`n`r`nThis can take 30-90 minutes."
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form, $text, 'Confirm repair',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }

    Start-UiWorker -Config $config
}

function Start-UiWorker {
    param([object]$Config)

    $state = $script:UiState
    try {
        if ($state.JobDir -and (Test-Path -LiteralPath $state.JobDir -PathType Container)) {
            try { Remove-Item -LiteralPath $state.JobDir -Recurse -Force } catch { }
        }
        $jobRoot = Join-Path (Get-SafeTempDirectory) ('Job-' + [Guid]::NewGuid().ToString('N'))
        Ensure-Directory $jobRoot
        $state.JobDir = $jobRoot
        $state.ConfigPath = Join-Path $jobRoot 'config.json'
        $state.LogPath = Join-Path $jobRoot (([string]$Config.action).ToLowerInvariant() + '.log')
        $state.StatusPath = Join-Path $jobRoot 'status.json'
        $state.ResultPath = Join-Path $jobRoot 'result.json'
        $state.StdOutPath = Join-Path $jobRoot 'worker.stdout.log'
        $state.StdErrPath = Join-Path $jobRoot 'worker.stderr.log'
        Write-JsonFile -Path $state.ConfigPath -Object $Config

        $workerScript = Join-Path $jobRoot 'worker.ps1'
        if ([string]::IsNullOrWhiteSpace($script:EngineScriptPath) -or -not (Test-Path -LiteralPath $script:EngineScriptPath -PathType Leaf)) {
            throw 'The installer engine path is unavailable.'
        }
        Copy-Item -LiteralPath $script:EngineScriptPath -Destination $workerScript -Force

        $jobPath = Join-Path $jobRoot 'job.json'
        $job = [pscustomobject]@{
            action = [string]$Config.action
            configPath = $state.ConfigPath
            logPath = $state.LogPath
            statusPath = $state.StatusPath
            resultPath = $state.ResultPath
        }
        Write-JsonFile -Path $jobPath -Object $job
        Set-UiResetWorkerState
        $state.WorkerStartedAt = Get-Date
        $state.WorkerBusy = $true
        $state.WorkerCompleted = $false
        $state.WorkerSuccess = $false
        $state.WorkerCanceled = $false
        $state.WorkerResult = $null
        $state.WorkerStatus = $null
        $state.LogBox.Clear()
        Set-UiPage -Index 2
        Set-UiProgress -Percent 0 -Stage 'Starting setup' -Message 'Launching the isolated setup worker.'
        Set-UiStageColor -Color $script:ColorInk
        $state.LogPathLabel.Text = "Full log file: $($state.LogPath)"
        $state.PercentLabel.Text = '0%'
        $state.ElapsedLabel.Text = '0:00'

        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argString = '-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "' + $workerScript + '" -WorkerMode'
        $previousJob = $env:GODOT_FORGE_WORKER_JOB
        $env:GODOT_FORGE_WORKER_JOB = $jobPath
        try {
            $process = Start-Process -FilePath $psExe -ArgumentList $argString -PassThru -WindowStyle Hidden `
                -RedirectStandardOutput $state.StdOutPath -RedirectStandardError $state.StdErrPath
        }
        finally {
            $env:GODOT_FORGE_WORKER_JOB = $previousJob
        }
        if ($null -eq $process) { throw 'The setup worker did not start.' }
        $state.WorkerProcess = $process
        $state.Timer.Start()
        Update-UiFooter
    }
    catch {
        $state.WorkerBusy = $false
        Show-UiError ('Could not start setup: ' + $_.Exception.Message)
        Set-UiPage -Index 1
    }
}

function Set-UiResetWorkerState {
    $state = $script:UiState
    if ($null -ne $state.Timer) { $state.Timer.Stop() }
    if ($null -ne $state.LogReader) {
        try { $state.LogReader.Dispose() } catch { }
        $state.LogReader = $null
    }
    if ($null -ne $state.LogStream) {
        try { $state.LogStream.Dispose() } catch { }
        $state.LogStream = $null
    }
    $state.WorkerProcess = $null
    $state.WorkerBusy = $false
    $state.WorkerCompleted = $false
    $state.WorkerSuccess = $false
    $state.WorkerCanceled = $false
    $state.WorkerResult = $null
    $state.WorkerStatus = $null
    $state.WorkerStartedAt = $null
}

function Read-UiWorkerLog {
    $state = $script:UiState
    if ([string]::IsNullOrWhiteSpace($state.LogPath) -or -not (Test-Path -LiteralPath $state.LogPath -PathType Leaf)) { return }
    if ($null -eq $state.LogReader) {
        try {
            $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
            $stream = New-Object IO.FileStream($state.LogPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
            $reader = New-Object IO.StreamReader($stream, (New-Object Text.UTF8Encoding($false)), $true)
            $state.LogStream = $stream
            $state.LogReader = $reader
        }
        catch {
            return
        }
    }
    try {
        $text = $state.LogReader.ReadToEnd()
    }
    catch {
        return
    }
    if ([string]::IsNullOrEmpty($text)) { return }

    $box = $state.LogBox
    $atEnd = ($box.TextLength -eq 0) -or ($box.SelectionStart -ge ($box.TextLength - 2))
    $box.AppendText($text)
    if ($box.TextLength -gt 5000000) {
        $keep = $box.Text.Substring($box.TextLength - 3500000)
        $box.Text = "[... earlier log lines trimmed from the viewer; the full file remains on disk ...]`r`n" + $keep
        $atEnd = $true
    }
    if ($atEnd) {
        $box.SelectionStart = $box.TextLength
        $box.ScrollToCaret()
    }
}

function Read-UiWorkerStatus {
    $state = $script:UiState
    if (-not (Test-Path -LiteralPath $state.StatusPath -PathType Leaf)) { return }
    $status = Read-JsonFile $state.StatusPath
    if ($null -eq $status) { return }
    $state.WorkerStatus = $status
    $percent = [int](Get-Prop $status 'percent' 0)
    $stage = [string](Get-Prop $status 'stage' 'Working')
    $message = [string](Get-Prop $status 'message' '')
    Set-UiProgress -Percent $percent -Stage $stage -Message $message
    $stateName = [string](Get-Prop $status 'state' 'running')
    if ($stateName -eq 'failed') { Set-UiStageColor -Color $script:ColorError }
    elseif ($stateName -eq 'success') { Set-UiStageColor -Color $script:ColorSuccess }
}

function Update-UiSetupTick {
    $state = $script:UiState
    if (-not $state.WorkerBusy -and -not $state.WorkerCompleted) { return }
    try {
        Read-UiWorkerLog
        Read-UiWorkerStatus
        if ($null -ne $state.WorkerStartedAt) {
            $span = (Get-Date) - $state.WorkerStartedAt
            $state.ElapsedLabel.Text = ('{0}:{1:00}' -f [int][Math]::Floor($span.TotalMinutes), $span.Seconds)
        }
        if ($null -ne $state.WorkerProcess) {
            $state.WorkerProcess.Refresh()
            if ($state.WorkerProcess.HasExited -and -not $state.WorkerCompleted) {
                Complete-UiWorker -ExitCode $state.WorkerProcess.ExitCode
            }
        }
    }
    catch {
        # Keep the log usable even if a status file is momentarily locked.
    }
}

function Complete-UiWorker {
    param([int]$ExitCode)

    $state = $script:UiState
    if ($state.WorkerCompleted) { return }
    Read-UiWorkerLog
    Read-UiWorkerStatus
    try { $state.LogReader.Dispose() } catch { }
    $state.LogReader = $null
    try { $state.LogStream.Dispose() } catch { }
    $state.LogStream = $null
    $state.Timer.Stop()

    $result = $null
    if (Test-Path -LiteralPath $state.ResultPath -PathType Leaf) {
        $result = Read-JsonFile $state.ResultPath
    }
    if ($null -eq $result) {
        $result = [pscustomobject]@{
            managedBy = $script:AppName
            success = $false
            action = [string]$state.SelectedAction
            message = "The setup worker exited with code $ExitCode but did not write a result file. Review the log."
            installDir = Get-CanonicalPath $state.Fields.InstallDir.Text
            appHome = Get-CanonicalPath $state.Fields.AppHome.Text
            appData = Get-CanonicalPath $state.Fields.AppData.Text
            port = [int]$state.Fields.Port.Value
            exePath = ''
            logPath = ''
            workingLogPath = $state.LogPath
            finishedAt = Get-IsoNow
            error = "Worker exit code $ExitCode"
        }
    }
    $state.WorkerResult = $result
    $success = ([bool](Get-Prop $result 'success' $false)) -and ($ExitCode -eq 0)
    $state.WorkerBusy = $false
    $state.WorkerCompleted = $true
    $state.WorkerSuccess = $success

    if ($success) {
        Set-UiProgress -Percent 100 -Stage 'Complete' -Message ([string](Get-Prop $result 'message' 'Setup completed successfully.'))
        Set-UiStageColor -Color $script:ColorSuccess
        $state.ProgressBar.Value = 100
        $state.PercentLabel.Text = '100%'
        $state.LogBox.AppendText("`r`n[installer] Setup completed successfully.`r`n")
    }
    else {
        $message = [string](Get-Prop $result 'message' 'Setup failed.')
        Set-UiProgress -Percent $state.ProgressBar.Value -Stage 'Setup failed' -Message $message
        Set-UiStageColor -Color $script:ColorError
        $state.LogBox.AppendText("`r`n[installer] ERROR: $message`r`n")
    }
    $archive = [string](Get-Prop $result 'logPath' '')
    if (-not $archive) { $archive = [string](Get-Prop $result 'workingLogPath' $state.LogPath) }
    if ($archive) { $state.LogPathLabel.Text = "Full log file: $archive" }
    $box = $state.LogBox
    $box.SelectionStart = $box.TextLength
    $box.ScrollToCaret()
    Populate-UiReport
    Populate-UiFinish
    Update-UiFooter
}

function Populate-UiReport {
    $state = $script:UiState
    if ($null -eq $state.ReportValues) { return }
    $result = $state.WorkerResult
    $action = if ($result) { [string](Get-Prop $result 'action' $state.SelectedAction) } else { $state.SelectedAction }
    $success = [bool]$state.WorkerSuccess
    if ($null -eq $result) {
        $state.ReportBanner.Text = 'No setup has been run yet.'
        $state.ReportBanner.ForeColor = $script:ColorMuted
        foreach ($key in $state.ReportValues.Keys) { $state.ReportValues[$key].Text = '' }
        return
    }

    if ($success) {
        $state.ReportBanner.Text = if ($action -eq 'Uninstall') { 'Uninstall completed. App Home projects were preserved.' } else { 'Setup completed successfully.' }
        $state.ReportBanner.ForeColor = $script:ColorSuccess
    }
    else {
        $state.ReportBanner.Text = "Setup failed: $([string](Get-Prop $result 'message' 'Unknown error'))"
        $state.ReportBanner.ForeColor = $script:ColorError
    }

    $state.ReportValues.Action.Text = $action
    $state.ReportValues.InstallDir.Text = [string](Get-Prop $result 'installDir' '')
    $state.ReportValues.AppHome.Text = [string](Get-Prop $result 'appHome' '')
    $state.ReportValues.AppData.Text = if ($action -eq 'Uninstall') {
        [string](Get-Prop $result 'appData' '') + $(if ([bool](Get-Prop $result 'appDataRemoved' $false)) { ' (removed)' } else { ' (kept)' })
    } else {
        [string](Get-Prop $result 'appData' '')
    }
    $state.ReportValues.Port.Text = [string](Get-Prop $result 'port' '')
    $state.ReportValues.Editor.Text = [string](Get-Prop $result 'exePath' '')
    $sprite = Get-Prop $result 'spriteSkills' $null
    if ($sprite) {
        $revision = [string](Get-Prop $sprite 'revision' '')
        if ($revision.Length -gt 12) { $revision = $revision.Substring(0, 12) }
        $state.ReportValues.Sprite.Text = ('{0} skills in {1}' -f [int](Get-Prop $sprite 'skills' 0), [string](Get-Prop $sprite 'skillsPath' ''))
        if ($revision) { $state.ReportValues.Sprite.Text += " @ $revision" }
    }
    elseif ($success -and $action -ne 'Uninstall') {
        $state.ReportValues.Sprite.Text = 'not installed'
    }
    else {
        $state.ReportValues.Sprite.Text = ''
    }
    $log = [string](Get-Prop $result 'logPath' '')
    if (-not $log) { $log = [string](Get-Prop $result 'workingLogPath' '') }
    $state.ReportValues.Log.Text = $log
    $notes = @()
    if (-not $success) {
        $notes += 'Partial managed files may remain. Use Repair to clean and retry, or Uninstall to remove them.'
        $notes += 'The full error and command output are in the log file.'
    }
    elseif ($action -eq 'Uninstall') {
        if ([bool](Get-Prop $result 'cleanupScheduled' $false)) { $notes += 'Final folder cleanup is scheduled after the wizard exits.' }
        $unknown = @(Get-Prop $result 'unknownFilesPreserved' @())
        if ($unknown.Count -gt 0) { $notes += 'Unknown files preserved: ' + ($unknown -join ', ') }
        if (-not [bool](Get-Prop $result 'appDataRemoved' $false)) { $notes += 'AppData was kept.' }
        $notes += 'App Home assets were kept.'
    }
    else {
        $notes += 'App Home is separate from the repository and preserved for future repairs.'
        $notes += 'Debug port is used for Godot''s editor debug server.'
    }
    if ([string](Get-Prop $result 'repoRevision' '')) { $notes += "Source revision: $([string](Get-Prop $result 'repoRevision' ''))" }
    if ($sprite) {
        $notes += "Sprite skills: $([string](Get-Prop $sprite 'skillsPath' ''))"
        if (-not [bool](Get-Prop $sprite 'packages' $false)) {
            $notes += 'Sprite Python packages did not install; run Repair or use the Agent Sprite Forge installer for its own runtime.'
        }
    }
    $state.ReportValues.Notes.Text = ($notes -join '  ')
    $state.ReportOpenInstall.Enabled = (Test-Path -LiteralPath ([string](Get-Prop $result 'installDir' '')) -PathType Container)
    $state.ReportOpenHome.Enabled = (Test-Path -LiteralPath ([string](Get-Prop $result 'appHome' '')) -PathType Container)
}

function Populate-UiFinish {
    $state = $script:UiState
    $result = $state.WorkerResult
    if ($null -eq $result) { return }
    $action = [string](Get-Prop $result 'action' $state.SelectedAction)
    $success = [bool]$state.WorkerSuccess
    $runEnabled = $false
    if (-not $success) {
        $state.FinishBadge.Text = 'STOPPED'
        $state.FinishBadge.ForeColor = $script:ColorError
        $state.FinishTitle.Text = 'Setup did not finish.'
        $state.FinishMessage.Text = [string](Get-Prop $result 'message' 'Review the log for details.')
        $state.FinishDetails.Text = "Use Settings to adjust the configuration, then retry. The log file is retained for debugging."
        $state.FinishExit.Enabled = $true
    }
    elseif ($action -eq 'Uninstall') {
        $state.FinishBadge.Text = 'REMOVED'
        $state.FinishBadge.ForeColor = $script:ColorSuccess
        $state.FinishTitle.Text = 'The instance was removed.'
        $state.FinishMessage.Text = 'The checkout, dependencies, and launchers are gone. App Home projects were kept.'
        $state.FinishDetails.Text = "App Home: $([string](Get-Prop $result 'appHome' ''))"
        $state.FinishExit.Enabled = $true
    }
    else {
        $state.FinishBadge.Text = 'READY'
        $state.FinishBadge.ForeColor = $script:ColorSuccess
        $state.FinishTitle.Text = 'Your isolated build is ready.'
        $state.FinishMessage.Text = "Launch the editor, then create or open a project in the App Home. The debug server listens on port $([string](Get-Prop $result 'port' ''))."
        $state.FinishDetails.Text = "Editor: $([string](Get-Prop $result 'exePath' ''))`r`nApp Home: $([string](Get-Prop $result 'appHome' ''))"
        $runEnabled = (Test-Path -LiteralPath ([string](Get-Prop $result 'exePath' '')) -PathType Leaf)
        $state.FinishExit.Enabled = $true
    }
    $state.FinishRun.Enabled = $runEnabled
    if ($runEnabled) {
        $state.FinishRun.BackColor = $script:ColorAccent
        $state.FinishRun.ForeColor = [Drawing.Color]::White
        $state.FinishRun.FlatAppearance.BorderColor = $script:ColorAccent
    }
    else {
        $state.FinishRun.BackColor = $script:ColorFieldLocked
        $state.FinishRun.ForeColor = $script:ColorMuted
        $state.FinishRun.FlatAppearance.BorderColor = $script:ColorBorder
    }
}

function Invoke-UiNext {
    $state = $script:UiState
    switch ($state.CurrentPage) {
        0 { Set-UiPage -Index 1 }
        1 { Start-UiAction }
        2 {
            if ($state.WorkerCompleted) { Set-UiPage -Index 3 }
        }
        3 {
            if ($state.WorkerSuccess) { Set-UiPage -Index 4 }
        }
    }
}

function Invoke-UiBack {
    $state = $script:UiState
    switch ($state.CurrentPage) {
        1 {
            if (-not $state.WorkerBusy) { Set-UiPage -Index 0 }
        }
        2 {
            if ($state.WorkerCompleted -and -not $state.WorkerBusy) {
                Set-UiPage -Index 1
            }
        }
        3 {
            if (-not $state.WorkerBusy) {
                Set-UiPage -Index 1
            }
        }
    }
}

function Invoke-UiCancel {
    $state = $script:UiState
    if ($state.WorkerBusy) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form,
            'Cancel the running setup? Partial files may remain in the install folder and can be removed with Uninstall or retried with Repair.',
            'Cancel setup',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Stop-UiWorker
        return
    }
    Close-UiForm
}

function Stop-UiWorker {
    $state = $script:UiState
    if ($null -ne $state.WorkerProcess) {
        try {
            $taskkill = Join-Path $env:SystemRoot 'System32\taskkill.exe'
            Start-Process -FilePath $taskkill -ArgumentList @('/PID', [string]$state.WorkerProcess.Id, '/T', '/F') -Wait -WindowStyle Hidden | Out-Null
        }
        catch { }
    }
    $state.Timer.Stop()
    try { if ($null -ne $state.LogReader) { $state.LogReader.Dispose() } } catch { }
    $state.LogReader = $null
    try { if ($null -ne $state.LogStream) { $state.LogStream.Dispose() } } catch { }
    $state.LogStream = $null
    $state.WorkerBusy = $false
    $state.WorkerCompleted = $true
    $state.WorkerSuccess = $false
    $state.WorkerCanceled = $true
    $state.WorkerProcess = $null
    Set-UiProgress -Percent $state.ProgressBar.Value -Stage 'Cancelled' -Message 'Setup was cancelled. Logs were retained for review.'
    Set-UiStageColor -Color $script:ColorError
    $state.LogBox.AppendText("`r`n[installer] Cancelled by the user.`r`n")
    $state.WorkerResult = [pscustomobject]@{
        managedBy = $script:AppName
        success = $false
        action = [string]$state.SelectedAction
        message = 'Setup was cancelled by the user.'
        installDir = Get-CanonicalPath $state.Fields.InstallDir.Text
        appHome = Get-CanonicalPath $state.Fields.AppHome.Text
        appData = Get-CanonicalPath $state.Fields.AppData.Text
        port = [int]$state.Fields.Port.Value
        exePath = ''
        logPath = ''
        workingLogPath = $state.LogPath
        finishedAt = Get-IsoNow
        error = 'Cancelled'
    }
    Populate-UiReport
    Populate-UiFinish
    Update-UiFooter
}

function Copy-UiLog {
    $state = $script:UiState
    $path = ''
    if ($null -ne $state.WorkerResult) {
        $path = [string](Get-Prop $state.WorkerResult 'logPath' '')
        if (-not $path) { $path = [string](Get-Prop $state.WorkerResult 'workingLogPath' '') }
    }
    if (-not $path) { $path = $state.LogPath }
    try {
        $text = ''
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        }
        elseif ($null -ne $state.LogBox -and $state.LogBox.TextLength -gt 0) {
            $text = $state.LogBox.Text
        }
        if ([string]::IsNullOrEmpty($text)) { throw 'The log is empty or not available yet.' }
        [System.Windows.Forms.Clipboard]::SetText($text)
        [System.Windows.Forms.MessageBox]::Show($state.Form, 'The setup log was copied to the clipboard.', 'Log copied', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
    }
    catch {
        Show-UiError ('Could not copy the log: ' + $_.Exception.Message)
    }
}

function Open-UiLog {
    $state = $script:UiState
    $path = ''
    if ($null -ne $state.WorkerResult) {
        $path = [string](Get-Prop $state.WorkerResult 'logPath' '')
        if (-not $path) { $path = [string](Get-Prop $state.WorkerResult 'workingLogPath' '') }
    }
    if (-not $path) { $path = $state.LogPath }
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Show-UiError 'The log file is not available yet.'
        return
    }
    try { Start-Process -FilePath $path | Out-Null } catch { Show-UiError ('Could not open the log: ' + $_.Exception.Message) }
}

function Open-UiFolder {
    param([ValidateSet('Install', 'AppHome')]$Which)

    $state = $script:UiState
    $path = ''
    if ($Which -eq 'Install') {
        if ($state.WorkerResult) { $path = [string](Get-Prop $state.WorkerResult 'installDir' '') }
        if (-not $path) { $path = Get-CanonicalPath $state.Fields.InstallDir.Text }
    }
    else {
        if ($state.WorkerResult) { $path = [string](Get-Prop $state.WorkerResult 'appHome' '') }
        if (-not $path) { $path = Get-CanonicalPath $state.Fields.AppHome.Text }
    }
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Container)) {
        Show-UiError 'That folder does not exist.'
        return
    }
    try {
        Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList ('"' + $path + '"') | Out-Null
    }
    catch { Show-UiError ('Could not open the folder: ' + $_.Exception.Message) }
}

function Run-UiInstance {
    $state = $script:UiState
    if ($null -eq $state.WorkerResult) { return }
    $root = [string](Get-Prop $state.WorkerResult 'installDir' '')
    $launch = Join-Path $root 'Launch.bat'
    if (-not (Test-Path -LiteralPath $launch -PathType Leaf)) {
        Show-UiError "Launch.bat was not found in:`r`n$root"
        return
    }
    try {
        Start-Process -FilePath $launch -WorkingDirectory $root | Out-Null
        $state.Closing = $true
        $state.Form.Close()
    }
    catch {
        Show-UiError ('Could not launch Godot: ' + $_.Exception.Message)
    }
}

function Close-UiForm {
    $script:UiState.Closing = $true
    $script:UiState.Form.Close()
}

function Invoke-UiFormClosing {
    param([System.Windows.Forms.FormClosingEventArgs]$EventArgs)

    $state = $script:UiState
    if ($state.Closing) { return }
    if ($state.WorkerBusy) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form,
            'A setup is still running. Cancel it and exit?',
            'Setup is running',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) {
            $EventArgs.Cancel = $true
            return
        }
        try {
            if ($null -ne $state.WorkerProcess) {
                $taskkill = Join-Path $env:SystemRoot 'System32\taskkill.exe'
                Start-Process -FilePath $taskkill -ArgumentList @('/PID', [string]$state.WorkerProcess.Id, '/T', '/F') -Wait -WindowStyle Hidden | Out-Null
            }
        }
        catch { }
        $state.WorkerBusy = $false
        $state.Closing = $true
    }
}

function Close-UiRuntime {
    $state = $script:UiState
    if ($null -ne $state.Timer) { $state.Timer.Stop() }
    if ($null -ne $state.LogReader) { try { $state.LogReader.Dispose() } catch { } }
    if ($null -ne $state.LogStream) { try { $state.LogStream.Dispose() } catch { } }
    if (-not $state.WorkerBusy -and $state.JobDir -and (Test-Path -LiteralPath $state.JobDir -PathType Container)) {
        $archive = ''
        if ($null -ne $state.WorkerResult) {
            $archive = [string](Get-Prop $state.WorkerResult 'logPath' '')
        }
        try {
            if ($archive -and (Test-Path -LiteralPath $archive -PathType Leaf)) {
                Remove-Item -LiteralPath $state.JobDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            else {
                foreach ($name in @('config.json', 'job.json', 'worker.ps1', 'status.json', 'result.json', 'worker.stdout.log', 'worker.stderr.log')) {
                    $target = Join-Path $state.JobDir $name
                    if (Test-Path -LiteralPath $target) {
                        Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
                    }
                }
            }
        }
        catch { }
    }
}

function Show-UiError {
    param([string]$Message)
    [void][System.Windows.Forms.MessageBox]::Show(
        $script:UiState.Form,
        $Message,
        'Godot Forge',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    )
}

function Browse-UiField {
    param([string]$Field)

    $state = $script:UiState
    $box = $state.Fields[$Field]
    if ($null -eq $box) { return }
    if ($Field -eq 'Imported') {
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Choose an imported source archive'
        $dialog.Filter = 'Zip archives (*.zip)|*.zip|All files (*.*)|*.*'
        $dialog.CheckFileExists = $true
        $dialog.Multiselect = $false
        if ($box.Text -and (Test-Path -LiteralPath $box.Text -PathType Leaf)) {
            $dialog.InitialDirectory = Split-Path -Parent (Get-CanonicalPath $box.Text)
        }
        if ($dialog.ShowDialog($state.Form) -eq [System.Windows.Forms.DialogResult]::OK) {
            $box.Text = $dialog.FileName
        }
        $dialog.Dispose()
        return
    }

    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.ShowNewFolderButton = $true
    if ($Field -eq 'InstallDir') {
        $dialog.Description = 'Choose the instance install directory (for example C:\Godot-Fork).'
        $current = Get-CanonicalPath $box.Text
        if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        elseif ($current) {
            $parent = Split-Path -Parent $current
            if ($parent -and (Test-Path -LiteralPath $parent -PathType Container)) { $dialog.SelectedPath = $parent }
        }
    }
    elseif ($Field -eq 'AppHome') {
        $dialog.Description = 'Choose the App Home under your user profile. Projects and assets live here.'
        $current = Get-CanonicalPath $box.Text
        if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        else { $dialog.SelectedPath = $env:USERPROFILE }
    }
    elseif ($Field -eq 'AppData') {
        $dialog.Description = 'Choose a dedicated per-instance folder under LocalAppData.'
        $current = Get-CanonicalPath $box.Text
        if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        else { $dialog.SelectedPath = $env:LOCALAPPDATA }
    }
    if ($dialog.ShowDialog($state.Form) -eq [System.Windows.Forms.DialogResult]::OK) {
        $box.Text = $dialog.SelectedPath
        if ($Field -eq 'InstallDir') {
            Update-UiInstallDefaults
            if ($state.SelectedAction -ne 'Install') { Try-UiLoadInstance -Announce:$false | Out-Null }
        }
    }
    $dialog.Dispose()
}

function Auto-UiDetectPort {
    $state = $script:UiState
    try {
        $reserved = @()
        try { $reserved = @(Get-ReservedPorts) } catch { }
        $port = Find-FreePort -Start $script:DefaultStartPort -Reserved $reserved
        $state.Fields.Port.Value = [Math]::Max([int]$state.Fields.Port.Minimum, [Math]::Min([int]$state.Fields.Port.Maximum, $port))
        $state.ConfigStateLabel.Text = "Detected free port $port."
        $state.ConfigStateLabel.ForeColor = $script:ColorSuccess
    }
    catch {
        Show-UiError ('Could not find a free TCP port: ' + $_.Exception.Message)
    }
}

function Start-InstallerUi {
    $form = New-InstallerUi
    Apply-UiStartupContext
    [void]$form.ShowDialog()
    $form.Dispose()
}

function Save-UiScreenshot {
    param(
        [System.Windows.Forms.Form]$Form,
        [string]$Path
    )
    $bitmap = New-Object Drawing.Bitmap($Form.Width, $Form.Height)
    try {
        $Form.DrawToBitmap($bitmap, (New-Object Drawing.Rectangle(0, 0, $bitmap.Width, $bitmap.Height)))
        $bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $bitmap.Dispose()
    }
}

function Invoke-UiSmokeTest {
    Initialize-UiTheme
    $form = New-InstallerUi
    $form.Show()
    [System.Windows.Forms.Application]::DoEvents()
    $outDir = [string]$env:GODOT_FORGE_SMOKE_OUT
    if ([string]::IsNullOrWhiteSpace($outDir)) { $outDir = Join-Path $env:TEMP 'godot-forge-ui-smoke' }
    Ensure-Directory $outDir
    try {
        Set-UiPage -Index 0
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page1-action.png')

        Set-UiPage -Index 1
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page2-config.png')

        # The configuration page scrolls; capture the bottom so the optional sprite
        # component section is part of the smoke output too.
        $flow = $script:UiState.ConfigFlow
        if ($null -ne $flow) {
            $maxY = [Math]::Max(0, $flow.DisplayRectangle.Height - $flow.ClientSize.Height)
            $flow.AutoScrollPosition = New-Object System.Drawing.Point(0, $maxY)
            [System.Windows.Forms.Application]::DoEvents()
            Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page2-config-bottom.png')
            $flow.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
            [System.Windows.Forms.Application]::DoEvents()
        }

        Set-UiAction -Action 'Repair'
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page2-repair.png')

        Set-UiAction -Action 'Install'
        Set-UiPage -Index 2
        $script:UiState.LogBox.Text = "[2026-11-27 02:30:00] [INFO] Godot Forge 1.0.0`r`n[2026-11-27 02:30:01] [INFO] Action: Install`r`n[2026-11-27 02:30:02] [INFO] Downloading portable Python 3.14.2...`r`n[2026-11-27 02:30:08] [INFO] Download complete.`r`n[2026-11-27 02:30:10] [INFO] Cloning repository...`r`n[2026-11-27 02:30:20] [INFO] Compiling with the isolated MinGW toolchain.`r`n"
        Set-UiProgress -Percent 55 -Stage 'Compiling Godot' -Message 'Building the editor. This can take 30-90 minutes on a typical PC.'
        $script:UiState.ElapsedLabel.Text = '12:34'
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page3-progress.png')

        $script:UiState.WorkerResult = [pscustomobject]@{
            managedBy = $script:AppName
            success = $true
            action = 'Install'
            message = 'Installation completed successfully.'
            installDir = 'C:\Godot'
            appHome = (Join-Path $env:USERPROFILE 'Godot')
            appData = (Join-Path $env:LOCALAPPDATA 'Godot\Godot')
            port = 7007
            exePath = 'C:\Godot\repo\bin\godot.windows.editor.x86_64.exe'
            repoRevision = 'abc1234'
            logPath = 'C:\Godot\logs\install-20261127-023000.log'
            appDataRemoved = $false
            cleanupScheduled = $false
            unknownFilesPreserved = @()
            finishedAt = Get-IsoNow
        }
        $script:UiState.WorkerSuccess = $true
        $script:UiState.WorkerCompleted = $true
        Populate-UiReport
        Populate-UiFinish
        Set-UiPage -Index 3
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page4-report.png')

        Set-UiPage -Index 4
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page5-finish.png')
    }
    finally {
        $form.Close()
        $form.Dispose()
    }
    return $outDir
}
