"""Run one build/test step in the user's logged-in Parallels session."""
from pathlib import Path
import argparse
import os
import subprocess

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
    if command == "shaders":
        code += r"Add-Type -Path ($p+'\Windows\Compile.cs'); [MikanShaders]::Build($b)"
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
    subprocess.run(["prlctl", "exec", vm, "--current-user", "powershell.exe", "-NoLogo",
                    "-NoProfile", "-NonInteractive", "-Command", code], check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["shaders", "test", "windows"])
    parser.add_argument("--qa", action="store_true", help="Run the isolated test builds")
    args = parser.parse_args()
    run(args.command, args.qa)
