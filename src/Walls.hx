package mods.hitboxes_and_reach;

import box2D.common.math.B2Vec2;
import box2D.dynamics.B2Fixture;
import box2D.dynamics.B2World;
import distributedObjects.HeroGameObjectOwner;
import dungeon.NavCollider;
import dungeon.Prop;
import facade.DBFacade;
import openfl.display.Graphics;

/**
 * What walls and scenery leave open around your hero, with the game's own test for an attack going
 * through a wall: whatever a ray meets that is not an actor, or is a prop, stops it.
 */
class Walls {
	/** One ray every three degrees. */
	static inline final RAYS = 120;
	/** How much sliding along a wall slows a dash, as measured on the game's physics. */
	static inline final FRICTION = 0.15;

	var facade:DBFacade;
	/** The face of the wall the last `meet` found: the direction pointing out of it. */
	var faceX:Float = 0;
	var faceY:Float = 0;
	/** The same for what stopped the last `sweep`. */
	var outX:Float = 0;
	var outY:Float = 0;

	public function new(facade:DBFacade) {
		this.facade = facade;
	}

	/**
	 * Fills the area in sight of (x, y) as far as `length`, drawn around (0, 0): the mask of your reach.
	 * False, drawing nothing, when the floor has no physics to ask.
	 */
	public function draw(into:Graphics, hero:HeroGameObjectOwner, x:Float, y:Float, length:Float):Bool {
		into.clear();
		var world:B2World = worldOf(hero);
		if (world == null)
			return false;
		into.beginFill(0xFFFFFF);
		for (i in 0...RAYS + 1) {
			var radians:Float = (i % RAYS) * 2 * Math.PI / RAYS;
			var dx:Float = Math.cos(radians) * length;
			var dy:Float = Math.sin(radians) * length;
			var open:Float = openTo(world, x, y, x + dx, y + dy);
			if (i == 0)
				into.moveTo(dx * open, dy * open);
			else
				into.lineTo(dx * open, dy * open);
		}
		into.endFill();
		return true;
	}

	/** Whether nothing solid stands between the two points. */
	public function clear(hero:HeroGameObjectOwner, x:Float, y:Float, toX:Float, toY:Float):Bool {
		var world:B2World = worldOf(hero);
		return world == null || openTo(world, x, y, toX, toY) >= 1;
	}

	/** How far from the first point to the second, from 0 to 1, something flying gets. */
	public function open(hero:HeroGameObjectOwner, x:Float, y:Float, toX:Float, toY:Float):Float {
		var world:B2World = worldOf(hero);
		return world == null ? 1 : openTo(world, x, y, toX, toY);
	}

	/**
	 * Where a dash of (moveX, moveY) really ends, from where the hero stands: as in the game, its body
	 * stops against walls and scenery, and slides along or around them when it comes in at an angle.
	 */
	public function dash(hero:HeroGameObjectOwner, moveX:Float, moveY:Float):Array<Float> {
		var world:B2World = worldOf(hero);
		var bodies = hero.navCollisions;
		var length:Float = Math.sqrt(moveX * moveX + moveY * moveY);
		if (world == null || bodies == null || bodies.length == 0 || length < 1)
			return [moveX, moveY];
		var body:NavCollider = bodies[0];
		var size:Float = Body.radius(body);
		var start = body.worldCenter;
		var x:Float = start.x;
		var y:Float = start.y;
		// Nothing in the way, the usual case: no need to walk it.
		if (sweep(world, x, y, moveX / length, moveY / length, length, size) >= length)
			return [moveX, moveY];
		// Short steps, each heading the dash's way again, as the game sets its speed again each time.
		var steps:Int = Std.int(Math.max(1, Math.ceil(length / 50)));
		for (step in 0...steps) {
			var restX:Float = moveX / steps;
			var restY:Float = moveY / steps;
			// A wall, then maybe a second one in a corner.
			for (turn in 0...3) {
				var rest:Float = Math.sqrt(restX * restX + restY * restY);
				if (rest < 0.5)
					break;
				var dirX:Float = restX / rest;
				var dirY:Float = restY / rest;
				var stop:Float = sweep(world, x, y, dirX, dirY, rest, size);
				x += dirX * stop;
				y += dirY * stop;
				if (stop >= rest)
					break;
				// What is left of the step, without the part that pushes into the wall.
				restX = dirX * (rest - stop);
				restY = dirY * (rest - stop);
				var into:Float = restX * outX + restY * outY;
				restX -= outX * into;
				restY -= outY * into;
				var slide:Float = Math.sqrt(restX * restX + restY * restY);
				if (slide <= 0)
					break;
				var kept:Float = Math.max(0, slide + FRICTION * into) / slide;
				restX *= kept;
				restY *= kept;
			}
		}
		return [x - start.x, y - start.y];
	}

	/**
	 * How far a body of radius `size` gets going from (x, y) the way of (dirX, dirY), up to `length`.
	 * When something stops it, `outX` and `outY` are left pointing away from it.
	 */
	function sweep(world:B2World, x:Float, y:Float, dirX:Float, dirY:Float, length:Float, size:Float):Float {
		var stop:Float = length;
		var wallX:Float = 0;
		var wallY:Float = 0;
		// Where on the body it is met: across and ahead of its centre.
		var metSide:Float = 0;
		var metFront:Float = 0;
		// Rays from across the front of the body, nearly edge to edge.
		for (i in 0...7) {
			var side:Float = size * 0.95 * (i - 3) / 3;
			var front:Float = Math.sqrt(size * size - side * side);
			var fromX:Float = x - dirY * side;
			var fromY:Float = y + dirX * side;
			var far:Float = length + front;
			var met:Float = meet(world, fromX, fromY, fromX + dirX * far, fromY + dirY * far) * far - front;
			if (met < stop) {
				stop = Math.max(0, met);
				wallX = faceX;
				wallY = faceY;
				metSide = side;
				metFront = front;
			}
		}
		if (stop >= length)
			return length;
		// Against a flat wall, its face is right there. Against an edge, the body rolls off it.
		var past:Float = size + 2;
		var atX:Float = x + dirX * stop;
		var atY:Float = y + dirY * stop;
		if (meet(world, atX, atY, atX - wallX * past, atY - wallY * past) >= 1) {
			wallX = (dirY * metSide - dirX * metFront) / size;
			wallY = (-dirX * metSide - dirY * metFront) / size;
		}
		outX = wallX;
		outY = wallY;
		return stop;
	}

	/** As `openTo`, for a body: sensors let it through. Keeps the face of the wall it finds. */
	function meet(world:B2World, x:Float, y:Float, toX:Float, toY:Float):Float {
		var nearest:Float = 1;
		var from:B2Vec2 = new B2Vec2(x / 50, y / 50);
		var to:B2Vec2 = new B2Vec2(toX / 50, toY / 50);
		if (from.x == to.x && from.y == to.y)
			return 1;
		world.RayCast(function(fixture:B2Fixture, point:B2Vec2, normal:B2Vec2, fraction:Float):Float {
			if (fixture.IsSensor() || fraction >= nearest)
				return 1;
			var id = ASCompat.asUint(fixture.GetBody().GetUserData());
			var object = facade.gameObjectManager.getReferenceFromId(id);
			if (object == null || Std.isOfType(object, Prop)) {
				nearest = fraction;
				faceX = normal.x;
				faceY = normal.y;
			}
			return 1;
		}, from, to);
		return nearest;
	}

	function worldOf(hero:HeroGameObjectOwner):B2World {
		var floor = hero.distributedDungeonFloor;
		return floor == null ? null : floor.box2DWorld;
	}

	/** How far along the line, from 0 to 1, the first solid thing is. */
	function openTo(world:B2World, x:Float, y:Float, toX:Float, toY:Float):Float {
		var nearest:Float = 1;
		// The physics world counts in fiftieths of a world unit.
		var from:B2Vec2 = new B2Vec2(x / 50, y / 50);
		var to:B2Vec2 = new B2Vec2(toX / 50, toY / 50);
		if (from.x == to.x && from.y == to.y)
			return 1;
		world.RayCast(function(fixture:B2Fixture, point:B2Vec2, normal:B2Vec2, fraction:Float):Float {
			var id = ASCompat.asUint(fixture.GetBody().GetUserData());
			var object = facade.gameObjectManager.getReferenceFromId(id);
			if ((object == null || Std.isOfType(object, Prop)) && fraction < nearest)
				nearest = fraction;
			return 1;
		}, from, to);
		return nearest;
	}
}
