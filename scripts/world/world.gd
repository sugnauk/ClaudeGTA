extends Node3D
## World root: builds London (layout, physics, LODs, landmarks, sites, prison),
## owns lighting/environment and reacts to time of day and weather.

signal progress(pct: float, text: String)

var city: CityLayout
var builder: ChunkBuilder
var phys: CityPhysics
var landmarks: Landmarks
var prison: PrisonBuilder
var sites := {}              # id -> SiteNode
var lod_nodes := {}          # chunk -> MeshInstance3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var rain_particles: CPUParticles3D
var chunk_root: Node3D
var dynamic_root: Node3D
var ready_done := false

func build_world() -> void:
	name = "World"
	Game.world = self
	_setup_environment()
	chunk_root = Node3D.new()
	chunk_root.name = "Chunks"
	add_child(chunk_root)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Dynamic"
	add_child(dynamic_root)
	Game.world_root = dynamic_root
	progress.emit(0.05, "Surveying the boroughs...")
	await get_tree().process_frame
	city = CityLayout.new(1337)
	city.generate()
	Game.city = city
	progress.emit(0.3, "Laying the roads...")
	await get_tree().process_frame
	builder = ChunkBuilder.new(city)
	phys = CityPhysics.new(city, get_world_3d().space)
	phys.build_all(builder)
	progress.emit(0.45, "Raising the skyline...")
	await get_tree().process_frame
	var lod_root := Node3D.new()
	lod_root.name = "LOD"
	add_child(lod_root)
	var cr := ChunkBuilder.chunk_range()
	var count := 0
	for cx in range(cr.position.x, cr.end.x):
		for cz in range(cr.position.y, cr.end.y):
			var ch := Vector2i(cx, cz)
			var mi := builder.build_lod(ch)
			lod_root.add_child(mi)
			lod_nodes[ch] = mi
			count += 1
			if count % 24 == 0:
				progress.emit(0.45 + 0.2 * count / float(cr.get_area()), "Raising the skyline...")
				await get_tree().process_frame
	add_child(builder.build_water())
	progress.emit(0.7, "Building landmarks...")
	await get_tree().process_frame
	var lm_root := Node3D.new()
	lm_root.name = "Landmarks"
	add_child(lm_root)
	landmarks = Landmarks.new(city, phys, lm_root)
	landmarks.build_all()
	prison = PrisonBuilder.new()
	prison.build(self)
	progress.emit(0.8, "Opening the shops...")
	await get_tree().process_frame
	var site_root := Node3D.new()
	site_root.name = "Sites"
	add_child(site_root)
	for id in city.sites.keys():
		var s: Dictionary = city.sites[id]
		var sn := SiteNode.new()
		site_root.add_child(sn)
		sn.setup(s, city.buildings[s.building])
		sites[id] = sn
		InteractionManager.register_site(sn)
	progress.emit(0.88, "Starting the traffic...")
	await get_tree().process_frame
	TrafficManager.setup(city)
	PedestrianManager.setup(city)
	WorldStreamingManager.setup(self)
	progress.emit(0.95, "Putting the kettle on...")
	await get_tree().process_frame
	ready_done = true
	Game.world_ready.emit()

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.5, 0.72)
	sky_mat.sky_horizon_color = Color(0.68, 0.72, 0.78)
	sky_mat.ground_horizon_color = Color(0.5, 0.5, 0.52)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.22)
	sky_mat.sun_angle_max = 20.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.66, 0.72)
	env.fog_density = 0.001
	env.fog_sky_affect = 0.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.05
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.2
	sun.light_energy = 1.2
	add_child(sun)
	rain_particles = CPUParticles3D.new()
	rain_particles.amount = 1200
	rain_particles.lifetime = 1.1
	rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_particles.emission_box_extents = Vector3(22, 1, 22)
	rain_particles.direction = Vector3(0.05, -1, 0)
	rain_particles.spread = 3.0
	rain_particles.gravity = Vector3(0, -30, 0)
	rain_particles.initial_velocity_min = 14.0
	rain_particles.initial_velocity_max = 18.0
	rain_particles.local_coords = false
	var qm := QuadMesh.new()
	qm.size = Vector2(0.03, 0.7)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/rain.gdshader")
	qm.material = rm
	rain_particles.mesh = qm
	rain_particles.particle_flag_align_y = true
	rain_particles.emitting = false
	add_child(rain_particles)

func _process(delta: float) -> void:
	if not ready_done:
		return
	var nf := TimeManager.night_factor()
	var elev := TimeManager.sun_elevation()
	var cloud := WeatherManager.cloud
	# sun/moon direction
	var sun_dir_elev := maxf(elev, 12.0) if nf < 0.5 else 35.0
	var az := TimeManager.minutes / 1440.0 * TAU + 0.6
	sun.rotation = Vector3(deg_to_rad(-sun_dir_elev), az, 0)
	var day_col := Color(1.0, 0.95, 0.86)
	var dusk := clampf(1.0 - absf(elev) / 18.0, 0.0, 1.0)
	var col := day_col.lerp(Color(1.0, 0.62, 0.38), dusk * (1.0 - nf))
	col = col.lerp(Color(0.55, 0.62, 0.85), nf)
	sun.light_color = col
	sun.light_energy = lerpf(1.25 * (1.0 - cloud * 0.55), 0.22, nf) + WeatherManager.flash * 3.0
	sun.shadow_enabled = nf < 0.7 and Game.settings.quality > 0
	env.ambient_light_energy = lerpf(0.85, 0.6, nf) + WeatherManager.flash
	var top_day := Color(0.33, 0.5, 0.74).lerp(Color(0.52, 0.55, 0.6), cloud)
	var hor_day := Color(0.7, 0.74, 0.8).lerp(Color(0.66, 0.67, 0.7), cloud)
	var top_night := Color(0.02, 0.03, 0.07)
	var hor_night := Color(0.12, 0.1, 0.12)   # sodium skyglow
	sky_mat.sky_top_color = top_day.lerp(top_night, nf)
	sky_mat.sky_horizon_color = hor_day.lerp(Color(0.95, 0.55, 0.35), dusk * (1.0 - nf) * (1.0 - cloud)).lerp(hor_night, nf)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	env.fog_density = WeatherManager.fog_density * (1.0 if Game.settings.quality > 0 else 1.4)
	env.fog_light_color = Color(0.62, 0.66, 0.72).lerp(Color(0.08, 0.08, 0.1), nf)
	# rain follows camera
	var cam := get_viewport().get_camera_3d()
	if cam:
		rain_particles.global_position = cam.global_position + Vector3(0, 12, 0) + (-cam.global_basis.z * 8.0)
	rain_particles.emitting = WeatherManager.rain > 0.05

func site(id: String) -> SiteNode:
	return sites.get(id)

func apply_quality() -> void:
	var q: int = clampi(int(Game.settings.quality), 0, 2)
	env.glow_enabled = q >= 1
	sun.directional_shadow_max_distance = [40.0, 80.0, 140.0][q]
	get_viewport().scaling_3d_scale = [0.7, 0.9, 1.0][q]
	if q == 0:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	else:
		get_viewport().msaa_3d = Viewport.MSAA_2X if q == 1 else Viewport.MSAA_4X
