Dim i, cmd
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "
For i = 0 To WScript.Arguments.Count - 1
    If i > 0 Then cmd = cmd & " "
    cmd = cmd & """" & Replace(WScript.Arguments(i), """", """""") & """"
Next
CreateObject("WScript.Shell").Run cmd, 0, True
