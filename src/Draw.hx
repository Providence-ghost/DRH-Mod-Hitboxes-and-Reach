package mods.hitboxes_and_reach;

import openfl.display.Shape;
import openfl.display.Sprite;

/** Draws the pieces of a reach into a sprite, replacing what it held. */
class Draw {
	public static function shapes(into:Sprite, list:Array<Shape2>, main:Int, ?tap:Int):Void {
		into.removeChildren();
		for (shape in list) {
			var piece = new Shape();
			var g = piece.graphics;
			var color:Int = shape.tint >= 0 ? shape.tint : (shape.tap && tap != null ? tap : main);
			if (shape.kind == Shape2.CIRCLE) {
				g.beginFill(color);
				g.drawCircle(shape.x, shape.y, shape.r);
				g.endFill();
			} else if (shape.kind == Shape2.BOX) {
				g.beginFill(color);
				g.drawRect(-shape.w, -shape.h, shape.w * 2, shape.h * 2);
				g.endFill();
				piece.x = shape.x;
				piece.y = shape.y;
				piece.rotation = shape.angle * 180 / Math.PI;
			} else {
				g.lineStyle(Math.max(2, shape.r * 2), color);
				g.moveTo(shape.x, shape.y);
				g.lineTo(shape.w, shape.h);
			}
			into.addChild(piece);
		}
	}
}
