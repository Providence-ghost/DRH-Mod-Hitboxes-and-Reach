package mods.reach_vision;

import box2D.common.math.B2Vec2;
import box2D.dynamics.B2Fixture;
import box2D.dynamics.B2World;
import distributedObjects.HeroGameObjectOwner;
import dungeon.Prop;
import facade.DBFacade;
import openfl.display.Graphics;

/**
 * What walls and scenery leave open around your hero, with the game's own test for an attack going
 * through a wall: whatever a ray meets that is not an actor, or is a prop, stops it.
 */
class Walls {
	/** One ray every two degrees. */
	static inline final RAYS = 180;

	var facade:DBFacade;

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
