@tool
extends EditorPlugin

const ColliderGizmoPlugin = preload("src/gpu_cloth_collider_gizmo.gd")
const SolverGizmoPlugin = preload("src/gpu_cloth_solver_gizmo.gd")

var _collider_gizmo: EditorNode3DGizmoPlugin
var _solver_gizmo: EditorNode3DGizmoPlugin


var dock := EditorDock.new()
var profiles := OptionButton.new()
var selection_hint := Label.new()
const FABRICS := ["cotton", "nylon", "wool", "silk", "denim", "leather"]

func _enter_tree() -> void:
	dock.title = "Одежда"
	dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	var box := VBoxContainer.new()
	dock.add_child(box)
	for preset in FABRICS: profiles.add_item(preset.capitalize())
	box.add_child(profiles)
	var attach := Button.new()
	attach.text = "Назначить ткань выбранному мешу"
	attach.pressed.connect(_attach)
	box.add_child(attach)
	var collider := Button.new()
	collider.text = "Добавить коллайдер"
	collider.pressed.connect(_collider)
	box.add_child(collider)
	selection_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selection_hint.text = "Выберите MeshInstance3D. В инспекторе решателя доступны закреплённые вершины, коллизии и физика. В ресурсе Fabric задаются натяжение и прочность шва."
	box.add_child(selection_hint)
	add_dock(dock)
	add_custom_type(
		"GPUClothSolver",
		"Node3D",
		preload("src/gpu_cloth_solver.gd"),
		get_editor_interface().get_base_control().get_theme_icon("MeshInstance3D", "EditorIcons")
	)
	add_custom_type(
		"GPUClothCollider",
		"Node3D",
		preload("src/gpu_cloth_collider.gd"),
		get_editor_interface().get_base_control().get_theme_icon("MeshInstance3D", "EditorIcons")
	)
	_collider_gizmo = ColliderGizmoPlugin.new()
	add_node_3d_gizmo_plugin(_collider_gizmo)
	_solver_gizmo = SolverGizmoPlugin.new()
	add_node_3d_gizmo_plugin(_solver_gizmo)


func _insert(parent: Node, child: Node, title: String) -> void:
	var history := get_undo_redo()
	history.create_action(title)
	history.add_do_method(parent, "add_child", child, true)
	history.add_do_property(child, "owner", EditorInterface.get_edited_scene_root())
	history.add_undo_method(parent, "remove_child", child)
	history.add_do_reference(child)
	history.commit_action()
	EditorInterface.edit_node(child)

func _attach() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size() != 1 or not selected[0] is MeshInstance3D:
		selection_hint.text = "Выберите один MeshInstance3D в дереве сцены."
		return
	var solver := GPUClothSolver.new()
	solver.name = "Cloth"
	solver.target_mesh = NodePath("..")
	var profile: FabricMaterial = load("res://addons/godot_gpu_cloth/fabrics/%s.tres" % FABRICS[profiles.selected])
	solver.fabric = profile.duplicate()
	_insert(selected[0], solver, "Назначить симуляцию ткани")

func _collider() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size() != 1 or not selected[0] is GPUClothSolver:
		selection_hint.text = "Выберите GPUClothSolver в дереве сцены."
		return
	var collider := GPUClothCollider.new()
	collider.name = "BodyCollider"
	_insert(selected[0], collider, "Добавить коллайдер ткани")

func _exit_tree() -> void:
	remove_dock(dock)
	dock.queue_free()
	remove_custom_type("GPUClothSolver")
	remove_custom_type("GPUClothCollider")
	remove_node_3d_gizmo_plugin(_collider_gizmo)
	remove_node_3d_gizmo_plugin(_solver_gizmo)
