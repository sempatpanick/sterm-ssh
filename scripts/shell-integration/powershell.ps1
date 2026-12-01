# Dot-source this file after setting up your normal prompt.
if (-not (Get-Variable STermPreviousPrompt -Scope Global -ErrorAction SilentlyContinue)) {
    $global:STermPreviousPrompt = $function:prompt
    $global:STermLastPromptHistoryId = $null

    function global:prompt {
        $lastCommandSucceeded = $?
        $entry = Get-History -Count 1
        $escape = [char]27
        $bell = [char]7
        $completion = ''

        if ($null -ne $entry -and $entry.Id -ne $global:STermLastPromptHistoryId) {
            $status = if ($lastCommandSucceeded) { 0 } else { 1 }
            $completion = "$escape]133;D;$status$bell"
        }
        $global:STermLastPromptHistoryId = if ($null -ne $entry) { $entry.Id }
        $original = & $global:STermPreviousPrompt
        "$completion$escape]133;A$bell$original$escape]133;B$bell"
    }
}
