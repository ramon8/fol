extends Label

func set_counter():
	set_text("FPS: " + str(Engine.get_frames_per_second()));

func _ready():
	set_counter()

func _physics_process(_delta: float):
	set_counter()
