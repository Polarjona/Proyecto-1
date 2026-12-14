extends SceneTree

## Comprueba que los retratos headshot siguen correspondiendo al cuerpo que el
## catálogo usa hoy. Si alguien cambia el cuerpo fijo, sustituye un .glb o edita
## un PNG sin regenerar, este test falla y dice qué hay que hacer.

const MANIFEST := "res://assets/ui/portraits/manifest.json"
const PORTRAITS := "res://assets/ui/portraits/"


func _initialize() -> void:
	var failures: Array[String] = []
	var manifest: Variant = null
	if not FileAccess.file_exists(MANIFEST):
		failures.append("Falta %s; ejecuta tools/render_portraits.gd." % MANIFEST)
	else:
		manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if not manifest is Dictionary:
			failures.append("El manifiesto de retratos no es un JSON de objetos.")
			manifest = null
	var data: Dictionary = manifest if manifest is Dictionary else {}
	var known := {}
	for entry in CharacterCatalog.CHARACTERS:
		var id := String(entry["id"])
		known[id] = true
		var variant := CharacterCatalog.fixed_variant(id)
		if variant < 0:
			failures.append("%s no tiene cuerpo fijo; el retrato no puede mantenerse al día." % id)
			continue
		var paths := CharacterCatalog.variant_paths(id)
		if paths.is_empty():
			failures.append("%s: no tiene modelos en el catálogo." % id)
			continue
		var model_path := String(paths[variant])
		if not FileAccess.file_exists(model_path):
			failures.append("%s: falta el modelo %s." % [id, model_path])
			continue
		if not data.has(id):
			failures.append("%s: falta en el manifiesto; ejecuta tools/render_portraits.gd." % id)
			continue
		var record: Dictionary = data[id]
		if int(record.get("variant", -1)) != variant:
			failures.append(
				"%s: el retrato se generó con el cuerpo %s y el catálogo usa el %d."
				% [id, str(record.get("variant", "?")), variant]
			)
		elif String(record.get("model", "")) != model_path:
			failures.append(
				"%s: el retrato se generó con %s y ahora usa %s."
				% [id, str(record.get("model", "?")), model_path]
			)
		elif String(record.get("model_md5", "")) != String(FileAccess.get_md5(model_path)):
			failures.append("%s: el .glb del retrato ha cambiado." % id)
		var portrait_path := PORTRAITS + id + ".png"
		if not FileAccess.file_exists(portrait_path):
			failures.append("%s: falta el PNG del retrato." % id)
		elif String(record.get("portrait_md5", "")) != String(FileAccess.get_md5(portrait_path)):
			failures.append("%s: el PNG del retrato cambió sin actualizar el manifiesto." % id)
		elif not ResourceLoader.exists(portrait_path):
			failures.append("%s: el retrato no está importado; reimporta el proyecto." % id)
	for id in data:
		if not known.has(String(id)):
			failures.append("%s: retrato sobrante, ya no está en el catálogo." % id)
	if failures.is_empty():
		print("OK: retratos al día (%d personajes)." % CharacterCatalog.CHARACTERS.size())
		quit(0)
		return
	for failure in failures:
		print("FAIL: ", failure)
	print("RESULT: %d FALLOS; ejecuta tools/render_portraits.gd y reimporta." % failures.size())
	quit(1)
