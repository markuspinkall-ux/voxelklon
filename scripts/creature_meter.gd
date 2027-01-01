extends Sprite3D
## World-space health meter, visually distinct from ship health.
var pixels:ImageTexture
var last:=-1
func setup(height_:float,range_:float=26.0)->void:
	position.y=height_
	billboard=BaseMaterial3D.BILLBOARD_ENABLED
	pixel_size=.006
	visibility_range_end=range_
	pixels=ImageTexture.create_from_image(Image.create(100,12,false,Image.FORMAT_RGBA8))
	texture=pixels
	update_hp(1.0,1.0)

func update_hp(hp:float,top:float)->void:
	visible=hp>0
	var count:=clampi(roundi(96.0*hp/maxf(top,.001)),0,96)
	if count==last:return
	last=count
	var img:=Image.create(100,12,false,Image.FORMAT_RGBA8)
	img.fill(Color("#241711"))
	img.fill_rect(Rect2i(2,2,96,8),Color("#662c27"))
	if count>0:img.fill_rect(Rect2i(2,2,count,8),Color("#d34f39").lerp(Color("#64c653"),float(count)/96.0))
	pixels.update(img)
