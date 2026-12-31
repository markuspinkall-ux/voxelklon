class_name Startmenu
## Trägt das Spiel ins Startmenü ein. Das Spiel macht das beim Start selbst, eine Installation gibt es nicht.
## Der Eintrag zeigt immer auf das zuletzt gestartete Programm und hat einen festen Dateinamen, darum gibt es nur einen.

const LNK_WRITE := "$s=(New-Object -ComObject WScript.Shell).CreateShortcut($env:DA_LNK);" \
	+ "$s.TargetPath=$env:DA_EXE;$s.WorkingDirectory=Split-Path $env:DA_EXE;$s.Description='Hijacked Ship';$s.Save()"

static func windows() -> bool:
	return OS.get_name() == "Windows"

## Nur das fertige Spiel, und nicht aus einem Zwischenordner (Windows startet Programme aus einer ZIP dort).
static func possible() -> bool:
	var exe := OS.get_executable_path().to_lower()
	return not Net.preview_client and OS.has_feature("template") and OS.get_name() in ["Linux", "Windows"] \
		and not exe.begins_with("/tmp/") and not "/temp/" in exe.replace("\\", "/")

static func file() -> String:
	return OS.get_data_dir().path_join("Microsoft/Windows/Start Menu/Programs/Hijacked Ship.lnk" if windows() \
		else "applications/hijacked-ship.desktop")

static func icon() -> String:
	return OS.get_data_dir().path_join("icons/hicolor/256x256/apps/hijacked-ship.png")

## Eintrag anlegen, berichtigen oder nach Cfg.menu_entry entfernen.
static func update(wait := false) -> void:
	if not possible():
		return
	# Der Vorgänger „Destroy All“ soll nicht daneben stehen bleiben
	for f in ["Microsoft/Windows/Start Menu/Programs/Destroy All.lnk"] if windows() else ["applications/destroy-all.desktop", "icons/hicolor/256x256/apps/destroy-all.png"]:
		if FileAccess.file_exists(OS.get_data_dir().path_join(f)):
			DirAccess.remove_absolute(OS.get_data_dir().path_join(f))
	if not Cfg.menu_entry:
		for f in [file()] if windows() else [file(), icon()]:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
	elif windows():
		_windows(wait)
	else:
		_linux()

static func _linux() -> void:
	var text := entry(OS.get_executable_path())
	if FileAccess.get_file_as_string(file()) == text and FileAccess.file_exists(icon()):
		return
	DirAccess.make_dir_recursive_absolute(icon().get_base_dir())
	DirAccess.make_dir_recursive_absolute(file().get_base_dir())
	(load("res://ui/symbol.png") as Texture2D).get_image().save_png(icon())
	var f := FileAccess.open(file(), FileAccess.WRITE)
	if f:
		f.store_string(text)

static func entry(exe: String) -> String:
	# In Exec gelten zwei Regeln übereinander: Anführungszeichen und die Rückstriche der Datei
	var run := exe.replace("\\", "\\\\\\\\").replace("%", "%%")
	for c in ["\"", "`", "$"]:
		run = run.replace(c, "\\\\" + c)
	return "\n".join(["[Desktop Entry]", "Type=Application", "Name=Hijacked Ship",
		"Comment=Piraten-Überlebensspiel für allein oder mit Freunden", "Exec=\"%s\"" % run,
		"Path=" + exe.get_base_dir().replace("\\", "\\\\"), "Icon=" + icon().replace("\\", "\\\\"),
		"Categories=Game;AdventureGame;", "Terminal=false", "StartupWMClass=Hijacked Ship", ""])

static func _windows(wait: bool) -> void:
	var exe := OS.get_executable_path().replace("/", "\\")
	if FileAccess.file_exists(file()) and Cfg.menu_exe == exe:
		return
	# Die Pfade gehen über die Umgebung, damit Sonderzeichen darin nichts auslösen können
	OS.set_environment("DA_EXE", exe)
	OS.set_environment("DA_LNK", file().replace("/", "\\"))
	var a := ["-NoProfile", "-NonInteractive", "-Command", LNK_WRITE]
	if wait:
		OS.execute("powershell.exe", a)
	else:
		OS.create_process("powershell.exe", a)
	Cfg.menu_exe = exe
	Cfg.save()
