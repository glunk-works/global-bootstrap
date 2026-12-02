#Requires -Version 7.2
<#
.SYNOPSIS
  One-command local apply of infra/ for the maintainer (#89).

.DESCRIPTION
  Run by a human at a console from an up-to-date checkout of main:

    git pull; pwsh scripts/apply.ps1

  It refuses a dirty tree or a HEAD other than origin/main, reads the restricted bucket name
  from a per-user file outside the repo and the two bounty-infra secrets from SSM Parameter
  Store, plans to a temp file, asks for an explicit "yes" and applies exactly that plan.
  The script never prints secrets or the restricted value (OpenTofu's own plan output can show the bucket name in a policy diff). The secrets are never written to any
  file. The restricted value is written only to the per-user apply.json and the temp plan file.

.PARAMETER Rotate
  Prompt (no echo) for both bounty-infra secrets instead of reading them from SSM. Prompted
  values are single-line; the operator key is one SSH public key line.
#>
[CmdletBinding()]
param(
  [switch]$Rotate
)

Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Text.Json
$ErrorActionPreference = 'Stop'
# A user profile may turn a native non-zero exit into a throw; this script reads exit codes itself.
$PSNativeCommandUseErrorActionPreference = $false

$AwsProfile = 'admin-sso'
$AwsRegion = 'us-east-1'
$BucketVar = 'bedrock_rag_source_bucket_name'

function Fail([string]$Message) {
  Write-Host "apply.ps1: $Message" -ForegroundColor Red
  exit 1
}

function Assert-Native([string]$Step) {
  if ($LASTEXITCODE -ne 0) {
    Fail "$Step failed (exit code $LASTEXITCODE)."
  }
}

# Console input still pending is drained with no echo, discarded, and stops the script, so it
# can never become a prompted value or reach the calling shell and its history file.
function Stop-IfInputPending([string]$Message) {
  if (-not [Console]::KeyAvailable) { return }
  $settle = [Diagnostics.Stopwatch]::StartNew()
  while ($settle.ElapsedMilliseconds -lt 250) {
    if ([Console]::KeyAvailable) {
      [void][Console]::ReadKey($true)
      $settle.Restart()
    } else {
      Start-Sleep -Milliseconds 10
    }
  }
  Fail $Message
}

$TypedAheadMessage = 'input typed ahead was discarded; nothing was applied. Run the script again and type nothing until it prompts.'
$SingleLineMessage = 'extra input after the prompted value was discarded; prompted values are single-line.'

# SecureString (or plain string) to plain text through a BSTR that is freed right after.
function ConvertTo-PlainText($Value) {
  if ($Value -is [string]) { return $Value }
  $bstr = [IntPtr]::Zero
  try {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Value)
    return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
  } finally {
    if ($bstr -ne [IntPtr]::Zero) {
      [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
  }
}

# --- Human at a console -----------------------------------------------------------------
if ([Console]::IsInputRedirected) {
  Fail 'standard input is redirected; run this script from a console, typing the answers yourself.'
}

# --- Repo location ----------------------------------------------------------------------
$repo = Split-Path -Parent $PSScriptRoot
$infra = Join-Path $repo 'infra'

# --- Tool check -------------------------------------------------------------------------
foreach ($tool in 'tofu', 'aws', 'git') {
  if (-not (Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue)) {
    Fail "$tool is not on PATH."
  }
}
$versionJson = & tofu version -json
Assert-Native 'tofu version'
try {
  $tofuVersionText = ($versionJson | Out-String | ConvertFrom-Json).terraform_version
  $tofuVersion = [version](($tofuVersionText -split '[-+]')[0])
} catch {
  Fail 'could not read the OpenTofu version from "tofu version -json".'
}
if ($tofuVersion -lt [version]'1.11.0') {
  Fail "OpenTofu $tofuVersion is too old; 1.11.0 or later is required (infra/backend.tf required_version)."
}

# --- Applied revision -------------------------------------------------------------------
& git -C $repo fetch origin '+refs/heads/main:refs/remotes/origin/main'
Assert-Native 'git fetch origin main'
$dirty = & git -C $repo status --porcelain --untracked-files=normal
Assert-Native 'git status'
if ($dirty) {
  Fail 'the working tree is not clean (modified or untracked files); commit, stash or remove them first.'
}
$head = (& git -C $repo rev-parse HEAD)
Assert-Native 'git rev-parse HEAD'
$mainTip = (& git -C $repo rev-parse refs/remotes/origin/main)
Assert-Native 'git rev-parse origin/main'
if ($head -ne $mainTip) {
  Fail 'HEAD is not origin/main; check out main and run git pull first.'
}
Write-Host "Applying commit $head"

# --- Cleanup scope ----------------------------------------------------------------------
$planFile = $null
$profileSet = $false
$previousProfile = $null
$tfVarNames = @()
$bucketName = $null
$vultrKey = $null
$operatorKey = $null

try {
  # --- Restricted value, before any AWS call ------------------------------------------
  $configDir = Join-Path (Join-Path $HOME '.config') 'global-bootstrap'
  $configFile = Join-Path $configDir 'apply.json'
  $bucketPattern = '\A[a-z0-9.-]{3,63}\z'

  if (Test-Path -LiteralPath $configFile -PathType Leaf) {
    $badFile = "apply.json at $configFile is unusable: it must be a JSON object whose $BucketVar is a valid S3 bucket name string."
    $doc = $null
    $candidate = $null
    try {
      $doc = [Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($configFile))
      $root = $doc.RootElement
      $prop = [Text.Json.JsonElement]::new()
      if ($root.ValueKind -eq [Text.Json.JsonValueKind]::Object -and
          $root.TryGetProperty($BucketVar, [ref]$prop) -and
          $prop.ValueKind -eq [Text.Json.JsonValueKind]::String) {
        $candidate = $prop.GetString()
      }
    } catch {
      $candidate = $null
    } finally {
      if ($null -ne $doc) { $doc.Dispose() }
    }
    if ($null -eq $candidate -or $candidate -cnotmatch $bucketPattern) {
      Fail $badFile
    }
    $bucketName = $candidate
  } else {
    # First run: the value is restricted, not secret, so the prompt is visible.
    Stop-IfInputPending $TypedAheadMessage
    $candidate = Read-Host $BucketVar
    Stop-IfInputPending $SingleLineMessage
    if ($candidate -isnot [string] -or $candidate -cnotmatch $bucketPattern) {
      Fail "the value is not a plausible S3 bucket name (3 to 63 lowercase letters, digits, '.' and '-'); nothing was written."
    }
    New-Item -ItemType Directory -Force -Path $configDir | Out-Null
    $json = (@{ $BucketVar = $candidate } | ConvertTo-Json -Compress) + "`n"
    [IO.File]::WriteAllText($configFile, $json, [Text.UTF8Encoding]::new($false))
    $bucketName = $candidate
  }

  # --- Credentials --------------------------------------------------------------------
  $previousProfile = [Environment]::GetEnvironmentVariable('AWS_PROFILE')
  $env:AWS_PROFILE = $AwsProfile
  $profileSet = $true

  & aws sts get-caller-identity --profile $AwsProfile --region $AwsRegion *> $null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "AWS session for $AwsProfile is not valid; running aws sso login."
    & aws sso login --profile $AwsProfile --region $AwsRegion
    & aws sts get-caller-identity --profile $AwsProfile --region $AwsRegion *> $null
    if ($LASTEXITCODE -ne 0) {
      Fail "aws sts get-caller-identity still fails for profile $AwsProfile after aws sso login."
    }
  }

  # --- CLI history, before any SSM read -----------------------------------------------
  $historyOut = & aws configure get cli_history --profile $AwsProfile --region $AwsRegion 2>$null
  $historyCode = $LASTEXITCODE
  if ($historyCode -eq 0 -and ("$historyOut").Trim() -ieq 'enabled') {
    Fail "the AWS CLI's history feature would record the decrypted secrets in its history database; turn cli_history off for profile $AwsProfile first."
  }
  if ($historyCode -ne 0 -and $historyCode -ne 1) {
    Fail "aws configure get cli_history failed (exit code $historyCode)."
  }

  # --- Secrets ------------------------------------------------------------------------
  function Read-BountySecret([string]$Name) {
    # Returns the value as stored, or $null when the parameter does not exist.
    $raw = & aws ssm get-parameter --name $Name --with-decryption --output json --profile $AwsProfile --region $AwsRegion 2>&1
    $code = $LASTEXITCODE
    $errText = (@($raw) | Where-Object { $_ -is [Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() }) -join "`n"
    $outText = (@($raw) | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) -join "`n"
    if ($code -ne 0) {
      if ($errText -match 'ParameterNotFound') { return $null }
      Fail "reading SSM parameter $Name failed (exit code $code)."
    }
    $doc = $null
    try {
      $doc = [Text.Json.JsonDocument]::Parse($outText)
      return $doc.RootElement.GetProperty('Parameter').GetProperty('Value').GetString()
    } catch {
      Fail "could not read the value of SSM parameter $Name from the CLI output."
    } finally {
      if ($null -ne $doc) { $doc.Dispose() }
    }
  }

  function Read-PromptedSecret([string]$Name, [bool]$IsKey) {
    Stop-IfInputPending $TypedAheadMessage
    $secure = Read-Host -AsSecureString $Name
    Stop-IfInputPending $SingleLineMessage
    $plain = ConvertTo-PlainText $secure
    try {
      if ($plain.Length -eq 0) { Fail "$Name is empty." }
      if ($IsKey -and $plain -cnotmatch '\A(ssh-ed25519|ssh-rsa|ecdsa-sha2-[A-Za-z0-9]+|sk-[A-Za-z0-9@.-]+) [A-Za-z0-9+/]+={0,2}( [^\r\n]*)?\z') {
        Fail "$Name is not one public-key line."
      }
    } finally {
      $plain = $null
    }
    return $secure
  }

  $vultrName = '/bounty-infra/vultr_api_key'
  $sshName = '/bounty-infra/operator_ssh_key'

  if ($Rotate) {
    $vultrKey = Read-PromptedSecret $vultrName $false
    $operatorKey = Read-PromptedSecret $sshName $true
  } else {
    $vultrKey = Read-BountySecret $vultrName
    if ($null -eq $vultrKey) { $vultrKey = Read-PromptedSecret $vultrName $false }
    $operatorKey = Read-BountySecret $sshName
    if ($null -eq $operatorKey) { $operatorKey = Read-PromptedSecret $sshName $true }
  }

  # --- Hand the values to tofu, after the last aws call --------------------------------
  # Each name is recorded before its variable is set, so a Ctrl+C between the two still cleans up.
  $tfVarNames += 'TF_VAR_bedrock_rag_source_bucket_name'
  $env:TF_VAR_bedrock_rag_source_bucket_name = $bucketName
  $tfVarNames += 'TF_VAR_bounty_infra_vultr_api_key'
  $env:TF_VAR_bounty_infra_vultr_api_key = ConvertTo-PlainText $vultrKey
  $tfVarNames += 'TF_VAR_bounty_infra_operator_ssh_key'
  $env:TF_VAR_bounty_infra_operator_ssh_key = ConvertTo-PlainText $operatorKey

  # --- Plan ---------------------------------------------------------------------------
  & tofu "-chdir=$infra" init -input=false -lockfile=readonly
  Assert-Native 'tofu init'
  $planFile = (New-TemporaryFile).FullName
  & tofu "-chdir=$infra" plan -input=false "-out=$planFile"
  Assert-Native 'tofu plan'

  # --- Warning ------------------------------------------------------------------------
  $planJson = & tofu "-chdir=$infra" show -json $planFile
  Assert-Native 'tofu show'
  $plan = $planJson | Out-String | ConvertFrom-Json
  $writesParameters = $false
  if ($plan.PSObject.Properties['resource_changes']) {
    foreach ($rc in $plan.resource_changes) {
      if ($rc.type -eq 'aws_ssm_parameter' -and
          (($rc.change.actions -contains 'create') -or ($rc.change.actions -contains 'update'))) {
        $writesParameters = $true
      }
    }
  }
  if ($writesParameters -and -not $Rotate) {
    Write-Host 'WARNING: this apply will write the bounty-infra SSM parameters with the values read from SSM or just prompted for.' -ForegroundColor Yellow
  }

  # --- Confirm and apply --------------------------------------------------------------
  Stop-IfInputPending $TypedAheadMessage
  $answer = Read-Host "Type 'yes' to apply exactly this plan"
  if ($answer -cne 'yes') {
    Write-Host 'Not confirmed; nothing was applied.'
    exit 1
  }
  & tofu "-chdir=$infra" apply -input=false $planFile
  Assert-Native 'tofu apply'
  Write-Host "Applied commit $head"
} finally {
  if ($null -ne $planFile -and (Test-Path -LiteralPath $planFile)) {
    Remove-Item -LiteralPath $planFile -Force -ErrorAction SilentlyContinue
  }
  foreach ($name in $tfVarNames) {
    Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
  }
  if ($profileSet) {
    if ($null -eq $previousProfile) {
      Remove-Item -LiteralPath 'Env:AWS_PROFILE' -ErrorAction SilentlyContinue
    } else {
      $env:AWS_PROFILE = $previousProfile
    }
  }
  $bucketName = $null
  $vultrKey = $null
  $operatorKey = $null
  $candidate = $null
  $json = $null
  $planJson = $null
  $plan = $null
}

if ($true) {
