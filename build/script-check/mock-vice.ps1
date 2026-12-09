[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'launcher-arguments.json'), (ConvertTo-Json -InputObject @($args)))
