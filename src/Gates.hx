package mods.hitboxes_and_reach;

import distributedObjects.DistributedDungeonFloor;
import distributedObjects.HeroGameObjectOwner;
import generatedCode.DungeonTileUsage;
import openfl.Vector;
import openfl.display.Shape;

/**
 * The floor's exit: the circles in the level's data that take you to the next floor. Only drawn, from
 * the same data the floor is built from: nothing is added to the game.
 */
class Gates {
	/** Its name in the level's data. */
	static inline final EXIT = "JASONS_DUNGEON_EXIT";

	public var art:Shape = new Shape();

	// What was drawn: the floor and its list of tiles, which changes as a floor grows.
	var floor:DistributedDungeonFloor;
	var tiles:Vector<DungeonTileUsage>;
	var count:Int = 0;
	var color:Int = -1;

	public function new() {
		// Drawn as one picture, so that circles that overlap do not get darker.
		art.cacheAsBitmap = true;
	}

	/** Has the exit drawn again at the next update. */
	public function redraw():Void {
		color = -1;
	}

	/** Draws the exit of the hero's floor, only when the floor or its tiles changed. */
	public function update(hero:HeroGameObjectOwner, wanted:Int):Void {
		var now:DistributedDungeonFloor = hero.distributedDungeonFloor;
		var list:Vector<DungeonTileUsage> = now == null ? null : @:privateAccess now.mTileNetworkComponents;
		if (list == null || now.dungeonFloorFactory == null) {
			art.graphics.clear();
			floor = null;
			return;
		}
		if (now == floor && list == tiles && list.length == count && wanted == color)
			return;
		var factory = now.dungeonFloorFactory.tileFactory;
		var library = @:privateAccess factory.mTileMap;
		var g = art.graphics;
		g.clear();
		var found:Bool = false;
		for (i in 0...list.length) {
			var tile:DungeonTileUsage = list[i];
			var data:Dynamic = library.itemFor(tile.tileId);
			if (data == null)
				continue;
			found = true;
			var x:Float = tile.x;
			var y:Float = tile.y;
			draw(data.LEObjects, x, y, wanted);
			draw(data.LETriggers, x, y, wanted);
		}
		// Nothing found: the tile library is still loading, so look again.
		if (!found)
			return;
		floor = now;
		tiles = list;
		count = list.length;
		color = wanted;
	}

	function draw(objects:Array<Dynamic>, tileX:Float, tileY:Float, fill:Int):Void {
		if (objects == null)
			return;
		var g = art.graphics;
		for (object in objects) {
			if (object.constant != EXIT)
				continue;
			g.lineStyle(2, fill, 1);
			g.beginFill(fill, 0.5);
			g.drawCircle(tileX + number(object.x), tileY + number(object.y), number(object.radius));
			g.endFill();
		}
	}

	/** The data leaves out a position of 0. */
	static function number(value:Dynamic):Float {
		if (value == null)
			return 0;
		var read:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(read) ? 0 : read;
	}
}
