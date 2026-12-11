-- Rex for Mac bundles its CLI here; elsewhere, such as a Linux host, rex is on PATH.
local bundled = os.getenv("HOME")
	.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

local file = io.open(bundled, "r")
if file then
	file:close()
	return bundled
end
return "rex"
