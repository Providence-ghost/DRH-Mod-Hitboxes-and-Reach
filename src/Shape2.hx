package mods.hitboxes_and_reach;

/**
 * One piece of an attack's reach, relative to the hero's centre, in world units.
 * CIRCLE: centre (x, y), radius r. BOX: centre (x, y), half sizes (w, h), angle in radians.
 * PATH: a shot from (x, y) to (w, h), radius r.
 */
class Shape2 {
	public static inline final CIRCLE = 0;
	public static inline final BOX = 1;
	public static inline final PATH = 2;

	public var kind:Int;
	public var x:Float;
	public var y:Float;
	public var w:Float;
	public var h:Float;
	public var r:Float;
	public var angle:Float;
	/** Part of a heal or a buff: enemies inside it do not turn red. */
	public var friendly:Bool = false;
	/** Part of the Meteor Orb's normal attack, drawn in its own color. */
	public var tap:Bool = false;
	/** Part of the stronger Brutes' fart, drawn with its own color and opacity. */
	public var fart:Bool = false;
	/** A color of its own, or -1 to take the color of the drawing. */
	public var tint:Int = -1;
	/** Drawn on the layer of what is only waiting, under every attack. */
	public var waits:Bool = false;
	/** A shot not about to leave yet: it does not turn hitboxes to the danger color. */
	public var calm:Bool = false;

	public function new(kind:Int, x:Float, y:Float, w:Float = 0, h:Float = 0, r:Float = 0, angle:Float = 0) {
		this.kind = kind;
		this.x = x;
		this.y = y;
		this.w = w;
		this.h = h;
		this.r = r;
		this.angle = angle;
	}

	/** How far from (0, 0) the shape goes, at most. */
	public function extent():Float {
		var near:Float = Math.sqrt(x * x + y * y);
		if (kind == BOX)
			return near + Math.sqrt(w * w + h * h);
		if (kind == PATH)
			return Math.max(near, Math.sqrt(w * w + h * h)) + r;
		return near + r;
	}

	/** Whether the point is inside, not counting the edge. */
	public function covers(px:Float, py:Float):Bool {
		var dx:Float = px - x;
		var dy:Float = py - y;
		if (kind == BOX) {
			var cos:Float = Math.cos(angle);
			var sin:Float = Math.sin(angle);
			return Math.abs(dx * cos + dy * sin) < w - 1 && Math.abs(dy * cos - dx * sin) < h - 1;
		}
		if (kind == PATH) {
			var sx:Float = w - x;
			var sy:Float = h - y;
			var length:Float = sx * sx + sy * sy;
			var t:Float = length <= 0 ? 0 : Math.max(0, Math.min(1, (dx * sx + dy * sy) / length));
			dx -= sx * t;
			dy -= sy * t;
		}
		var inner:Float = r - 1;
		return inner > 0 && dx * dx + dy * dy < inner * inner;
	}

	/** Points along the edge, [x, y, x, y...], clockwise on screen. A circle starts at its top. */
	public function edge():Array<Float> {
		var points:Array<Float> = [];
		if (kind == CIRCLE) {
			arc(points, x, y, r, -Math.PI / 2, Math.PI * 2);
		} else if (kind == BOX) {
			var cos:Float = Math.cos(angle);
			var sin:Float = Math.sin(angle);
			// From the middle of one side, round the four corners and back.
			var corners:Array<Float> = [0.0, -h, w, -h, w, h, -w, h, -w, -h, 0.0, -h];
			for (i in 0...5) {
				var fromX:Float = corners[i * 2];
				var fromY:Float = corners[i * 2 + 1];
				var sideX:Float = corners[i * 2 + 2] - fromX;
				var sideY:Float = corners[i * 2 + 3] - fromY;
				var steps:Int = Std.int(Math.max(1, Math.ceil(Math.sqrt(sideX * sideX + sideY * sideY) / 8)));
				for (step in 0...steps) {
					var lx:Float = fromX + sideX * step / steps;
					var ly:Float = fromY + sideY * step / steps;
					points.push(x + lx * cos - ly * sin);
					points.push(y + lx * sin + ly * cos);
				}
			}
		} else {
			// A shot's path: along one side, round its end, back, and round its start.
			var direction:Float = Math.atan2(h - y, w - x);
			var half:Float = Math.max(1, r);
			side(points, direction - Math.PI / 2, half, false);
			arc(points, w, h, half, direction - Math.PI / 2, Math.PI);
			side(points, direction + Math.PI / 2, half, true);
			arc(points, x, y, half, direction + Math.PI / 2, Math.PI);
		}
		return points;
	}

	static function arc(points:Array<Float>, cx:Float, cy:Float, radius:Float, from:Float, turn:Float):Void {
		var steps:Int = Std.int(Math.max(12, Math.min(180, Math.ceil(radius * turn / 8))));
		for (i in 0...steps) {
			var at:Float = from + turn * i / steps;
			points.push(cx + Math.cos(at) * radius);
			points.push(cy + Math.sin(at) * radius);
		}
	}

	/** One long side of a shot's path, `half` away from it towards `out`. */
	function side(points:Array<Float>, out:Float, half:Float, back:Bool):Void {
		var sx:Float = w - x;
		var sy:Float = h - y;
		var steps:Int = Std.int(Math.max(1, Math.ceil(Math.sqrt(sx * sx + sy * sy) / 8)));
		for (i in 0...steps) {
			var t:Float = back ? 1 - i / steps : i / steps;
			points.push(x + sx * t + Math.cos(out) * half);
			points.push(y + sy * t + Math.sin(out) * half);
		}
	}

	/** Whether a circle of radius `size` at (px, py) overlaps this shape. */
	public function touches(px:Float, py:Float, size:Float):Bool {
		var dx:Float = px - x;
		var dy:Float = py - y;
		if (kind == BOX) {
			var cos:Float = Math.cos(angle);
			var sin:Float = Math.sin(angle);
			var lx:Float = dx * cos + dy * sin;
			var ly:Float = dy * cos - dx * sin;
			dx = lx - Math.max(-w, Math.min(w, lx));
			dy = ly - Math.max(-h, Math.min(h, ly));
			return dx * dx + dy * dy <= size * size;
		}
		if (kind == PATH) {
			var sx:Float = w - x;
			var sy:Float = h - y;
			var length:Float = sx * sx + sy * sy;
			var t:Float = length <= 0 ? 0 : Math.max(0, Math.min(1, (dx * sx + dy * sy) / length));
			dx -= sx * t;
			dy -= sy * t;
		}
		var reach:Float = r + size;
		return dx * dx + dy * dy <= reach * reach;
	}
}
