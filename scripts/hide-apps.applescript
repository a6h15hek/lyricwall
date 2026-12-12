-- Hides every visible app except Chrome and LyricWall; returns their names joined by "|".
set keep to {"Google Chrome", "LyricWall"}
set hiddenNames to {}
tell application "System Events"
	set procNames to name of every process whose background only is false and visible is true
	repeat with n in procNames
		set n to n as text
		if keep does not contain n then
			try
				set visible of process n to false
				set end of hiddenNames to n
			end try
		end if
	end repeat
end tell
set my text item delimiters to "|"
return hiddenNames as text
