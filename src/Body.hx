package mods.hitboxes_and_reach;

import actor.ActorGameObject;
import dungeon.CircleNavCollider;
import dungeon.NavCollider;
import dungeon.RectangleNavCollider;
import openfl.display.Shape;

/** The hitbox of one actor, an enemy or a hero, and its drawing. */
class Body {
	/** The outline. */
	public var art:Shape = new Shape();
	/** The inside, on a layer shared by all hitboxes so that they do not add up. */
	public var fill:Shape = new Shape();

	var color:Int = -1;

	public function new() {}

	/** Forgets the color drawn, so that `show` draws the hitbox again. */
	public function redraw():Void {
		color = -1;
	}

	/** Whether any of these shapes, placed at (fromX, fromY), touches the actor. */
	public function touchedBy(actor:ActorGameObject, list:Array<Shape2>, fromX:Float, fromY:Float, friendly:Bool = false):Bool {
		var bodies = actor.navCollisions;
		if (bodies == null)
			return false;
		for (i in 0...bodies.length) {
			var body:NavCollider = bodies[i];
			var at = body.worldCenter;
			var size:Float = radius(body);
			for (shape in list) {
				if (!shape.calm && shape.friendly == friendly && shape.touches(at.x - fromX, at.y - fromY, size))
					return true;
			}
		}
		return false;
	}

	/** Follows the actor, redrawing only when the color changes. */
	public function show(actor:ActorGameObject, wanted:Int):Void {
		var bodies = actor.navCollisions;
		if (bodies == null || bodies.length == 0) {
			art.visible = false;
			return;
		}
		art.visible = true;
		var origin = actor.worldCenter;
		art.x = origin.x;
		art.y = origin.y;
		if (Foe.moveNow || wanted != color) {
			fill.x = origin.x;
			fill.y = origin.y;
		}
		if (wanted == color)
			return;
		color = wanted;
		var g = art.graphics;
		g.clear();
		var inside = fill.graphics;
		inside.clear();
		for (i in 0...bodies.length) {
			var body:NavCollider = bodies[i];
			var x:Float = body.worldCenter.x - origin.x;
			var y:Float = body.worldCenter.y - origin.y;
			g.lineStyle(2, color, 0.95);
			inside.beginFill(color);
			if (Std.isOfType(body, RectangleNavCollider)) {
				var box:RectangleNavCollider = cast body;
				var w:Float = @:privateAccess box.mHalfWidth;
				var h:Float = @:privateAccess box.mHalfHeight;
				g.drawRect(x - w * 50, y - h * 50, w * 100, h * 100);
				inside.drawRect(x - w * 50, y - h * 50, w * 100, h * 100);
			} else {
				g.drawCircle(x, y, radius(body));
				inside.drawCircle(x, y, radius(body));
			}
			inside.endFill();
		}
	}

	/** The inside shows when the outline does. */
	public function sync():Void {
		if (fill.visible != art.visible)
			fill.visible = art.visible;
	}

	/** Radius in world units; a rectangle is taken as a circle of its mean half size. */
	public static function radius(body:NavCollider):Float {
		// The physics world counts in fiftieths of a world unit.
		if (Std.isOfType(body, CircleNavCollider)) {
			var circle:CircleNavCollider = cast body;
			return circle.radius * 50;
		}
		if (Std.isOfType(body, RectangleNavCollider)) {
			var box:RectangleNavCollider = cast body;
			var halfW:Float = @:privateAccess box.mHalfWidth;
			var halfH:Float = @:privateAccess box.mHalfHeight;
			return (halfW + halfH) * 25;
		}
		return 0;
	}
}
