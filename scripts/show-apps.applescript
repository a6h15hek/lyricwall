-- Shows every app again (undo for hide-apps.applescript).
tell application "System Events"
	set procNames to name of every process whose background only is false and visible is false
	repeat with n in procNames
		try
			set visible of process (n as text) to true
		end try
	end repeat
end tell
