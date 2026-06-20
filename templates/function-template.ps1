function Get-ExampleItem {
    <#
    .SYNOPSIS
    Returns example item objects.

    .DESCRIPTION
    Replace this template with a focused advanced function. Keep output object-based
    so callers can pipe, filter, export, or test results.

    .PARAMETER Name
    One or more item names.

    .EXAMPLE
    'alpha', 'beta' | Get-ExampleItem
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Name
    )

    begin {
        Set-StrictMode -Version Latest
    }

    process {
        foreach ($itemName in $Name) {
            [pscustomobject]@{
                Name      = $itemName
                Timestamp = Get-Date
            }
        }
    }
}
