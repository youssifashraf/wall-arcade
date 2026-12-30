# Run by the setup program: installs Iriun Webcam from the maker's own installer beside this file.
# Windows asks the user for permission, and shows there whose program it is.
try {
    $p = Start-Process -FilePath "$PSScriptRoot\iriun\IriunWebcam-setup.exe" -ArgumentList '/S' -Verb RunAs -PassThru
    $null = $p.Handle  # without this the exit code is lost
    $p.WaitForExit()   # not -Wait: that would also wait for Iriun itself, if its installer opens it
    exit $p.ExitCode
} catch {
    exit 1  # permission refused
}
