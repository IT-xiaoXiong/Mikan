"""Run one build/test step in the user's logged-in Parallels session."""
from pathlib import Path
import argparse
import os
import subprocess
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]


def run(command, qa=False):
    shared = os.environ.get("MIKAN_WINDOWS_ROOT")
    if not shared:
        shared = "\\\\Mac\\Home\\" + str(ROOT.relative_to(Path.home())).replace("/", "\\")
    code = ("$ErrorActionPreference='Stop'; [Console]::OutputEncoding=[Text.UTF8Encoding]::new(); "
            "$p='" + shared.replace("'", "''") + "'; $b=$p+'\\.build\\windows'; "
            "$d=$p+'\\dist\\Windows'; ")
    if qa:
        code += r"$d=$b+'\qa'; "
    ids = [uuid4().hex for _ in range(2)] if command == "setup-test" else []
    if command == "shaders":
        code += r"Add-Type -Path ($p+'\Windows\Compile.cs'); [MikanShaders]::Build($b)"
    elif command in ("setup-build", "setup-test"):
        if ids:
            code += f"$ids=@('{ids[0]}','{ids[1]}'); $index=0; "
        code += r"""
          $test = """ + ("$true" if command == "setup-test" else "$false") + r"""
          if ($test) {
              [void][IO.Directory]::CreateDirectory($b+'\setup-qa')
              Add-Type -ReferencedAssemblies 'System.Drawing' -Path ($p+'\Windows\SetupCheck.cs')
          }
          foreach ($suffix in @('ARM64','x64')) {
              $arch = $suffix.ToLowerInvariant()
              $opts = @('/INPUTCHARSET','UTF8','/V2','/WX',('/DART='+$b),('/DPAYLOAD='+$d),
                        ('/DARCH='+$arch),('/DSUFFIX='+$suffix))
              if ($test) {
                  $id = $ids[$index]
                  $index += 1
                  $opts += ('/DQA='+$id)
              }
              & ($b+'\tools\nsis-3.13\Bin\makensis.exe') @opts ($p+'\Windows\Setup.nsi')
              if ($LASTEXITCODE -ne 0) {throw ('Failed setup build for '+$arch)}
              if ($test) { [MikanSetupCheck]::Run($b,$d,$id,$suffix) }
              else { Write-Output ('Built Mikan-Windows-'+$arch+'-Setup.exe') }
          }
        """
    elif command == "lab":
        code += r"""
          foreach($arch in @('ARM64','x64')) {
              & ($b+'\lab\Mikan-Lab-'+$arch+'.exe') --check
              if ($LASTEXITCODE -ne 0) {throw ('Motion lab failed for '+$arch)}
          }
        """
    elif command == "test":
        code += r"""
          foreach($arch in @('aarch64','x86_64')) {
              & ($b+'\test-'+$arch+'.exe')
              if ($LASTEXITCODE -ne 0) {throw ('Failed test for '+$arch)}
          }
        """
    elif command == "windows":
        code += r"""
          # WindowCheck verifies the specific QA classes and process IDs before posting any events.
          Add-Type -ReferencedAssemblies 'System.Drawing' -Path ($p+'\Windows\WindowCheck.cs')
          foreach($arch in @('ARM64','x64')) {
              $outputDir = if ($arch -eq 'ARM64') { $b } else { $null }
              [MikanWindowCheck]::Run(($d+'\Mikan-'+$arch+'.exe'),$outputDir)
          }
        """
    vm = os.environ.get("MIKAN_VM", "Windows 11")
    try:
        subprocess.run(["prlctl", "exec", vm, "--current-user", "powershell.exe", "-NoLogo",
                        "-NoProfile", "-NonInteractive", "-Command", code], check=True)
    finally:
        # The guest sometimes holds a lock on the shared EXE after it exits.
        # Delete only files created for this run, from the host.
        for token in ids:
            (ROOT / ".build/windows/setup-qa" / (token + ".exe")).unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["shaders", "lab", "test", "windows", "setup-build", "setup-test"])
    parser.add_argument("--qa", action="store_true", help="Run the isolated test builds")
    args = parser.parse_args()
    run(args.command, args.qa)
