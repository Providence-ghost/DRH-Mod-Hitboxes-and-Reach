package mods.hitboxes_and_reach;

import openfl.display.Graphics;

/**
 * The edge of your reach, filled clockwise from the top as a charged attack builds up. Where pieces of
 * the reach overlap, only the outer edge is drawn. Its color is a slightly paler shade of the reach's.
 */
class Outline {
	public static function draw(g:Graphics, list:Array<Shape2>, part:Float, reachColor:Int):Void {
		g.clear();
		if (part <= 0)
			return;
		// The Meteor Orb's normal attack does not charge: it gets no outline.
		var pieces:Array<Shape2> = [for (shape in list) if (!shape.tap) shape];
		// A little thicker once full.
		g.lineStyle(part >= 1 ? 4 : 3, paler(reachColor));
		for (shape in pieces)
			trace2(g, shape, pieces, part);
	}

	/** The whole outer edge of overlapping pieces, added to what `g` holds. */
	public static function edges(g:Graphics, pieces:Array<Shape2>, color:Int):Void {
		g.lineStyle(2, color);
		for (shape in pieces)
			trace2(g, shape, pieces, 1);
	}

	/** A third of the way to white. */
	static function paler(color:Int):Int {
		var red:Int = (color >> 16) & 0xFF;
		var green:Int = (color >> 8) & 0xFF;
		var blue:Int = color & 0xFF;
		red += Std.int((255 - red) / 3);
		green += Std.int((255 - green) / 3);
		blue += Std.int((255 - blue) / 3);
		return (red << 16) | (green << 8) | blue;
	}

	static function trace2(g:Graphics, shape:Shape2, pieces:Array<Shape2>, part:Float):Void {
		var points:Array<Float> = shape.edge();
		var count:Int = Std.int(points.length / 2);
		var steps:Int = Std.int(Math.ceil(part * count));
		var drawing:Bool = false;
		for (i in 0...steps + 1) {
			var x:Float = points[(i % count) * 2];
			var y:Float = points[(i % count) * 2 + 1];
			var hidden:Bool = false;
			for (other in pieces) {
				var piece:Shape2 = other;
				if (piece != shape && piece.covers(x, y)) {
					hidden = true;
					break;
				}
			}
			if (hidden)
				drawing = false;
			else if (drawing)
				g.lineTo(x, y);
			else {
				g.moveTo(x, y);
				drawing = true;
			}
		}
	}
}
