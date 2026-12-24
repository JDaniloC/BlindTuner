extends GutTest

# `AudioManager._recorte` lê os bytes como PCM de 16 bits: importada comprimida (o padrão do Godot
# é QOA), a gravação vira chiado. Os .import ficam fora do git, então o padrão vem do project.godot.

func test_the_project_imports_recordings_as_pcm():
	var padrao: Dictionary = ProjectSettings.get_setting("importer_defaults/wav", {})
	assert_eq(padrao.get("compress/mode"), 0)

func test_every_recording_is_pcm():
	var vistas := 0
	for pasta in DirAccess.get_directories_at("res://assets/som"):
		for arquivo in DirAccess.get_files_at("res://assets/som/" + pasta):
			if arquivo.ends_with(".wav"):
				var gravacao: AudioStreamWAV = load("res://assets/som/%s/%s" % [pasta, arquivo])
				assert_eq(gravacao.format, AudioStreamWAV.FORMAT_16_BITS, "%s/%s" % [pasta, arquivo])
				vistas += 1
	assert_gt(vistas, 0)
