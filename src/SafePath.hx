package mods.hitboxes_and_reach;

import box2D.collision.shapes.B2CircleShape;
import box2D.collision.shapes.B2PolygonShape;
import box2D.dynamics.B2Body;
import box2D.dynamics.B2Fixture;
import dBGlobals.DBGlobal;
import distributedObjects.DistributedDungeonFloor;
import distributedObjects.NPCGameObject;

/** A room of the floor, by its top-left corner. */
typedef PathTile = {
	var x:Float;
	var y:Float;
}

/**
 * A walking-cost map of the floor and the cheapest way from any spot to the exit. Walls block; standing
 * in a trap circle costs a lot, in a mob circle less, so the route goes around them whenever it can.
 * Built a little each frame (the mod runs interpreted), then read cheaply as the hero moves.
 * From the Trap Radar mod by Drandox.
 */
class SafePath {
	/** The width of a room, as the game lays them. */
	static inline var TILE_SIZE = 900;
	// Per-cell costs (a plain step is 10, so crossing one mob cell is worth a 30-cell walk around).
	// The queue holds 16384 buckets, so the largest step cost (14 + SPIKE_UP_COST) must stay under 16384.
	public static inline var TRAP_COST = 480;
	/** Spike tiles cost far more than a mob circle, so the line only crosses a spike row when there is
		truly no other way (it used to pick spikes over a longer way past mobs). */
	public static inline var SPIKE_COST = 1900;
	/** Spikes standing up right now (seen up, not timed, not pop-up): the game makes them solid, so the line
		only crosses them when there is no other way at all (the room is sealed until a plate or switch). */
	public static inline var SPIKE_UP_COST = 16000;
	/** Standing spikes are solid blocks in the game, wider than the part that hurts: the line keeps this far
		from their hit circle, so it never shows a gap at a row end that is too narrow to walk (user, 13 Dec). */
	public static inline var STANDING_REACH = 36.0;
	/** Battleheim's small spike tiles (radius 35) stand in mazes with lanes only about 130 wide: the wide
	 * margin filled the lanes and hid the line (floor 8). Barrows' big tiles keep the wide one. */
	public static inline var STANDING_REACH_SMALL = 24.0;
	/** How far past a spike's own hit circle the route keeps its middle. Less than the full hero size:
		the full size sealed the narrow gaps at the ends of Barrows spike rows that players walk through. */
	public static inline var SPIKE_REACH = 18.0;
	/** Heroes' body size from the middle: the game triggers when the body, not the centre, touches. */
	public static inline var HERO_RADIUS = 22.0;
	public static inline var SPAWN_COST = 300;
	/** A light cost just outside every circle, so the route passes with a gap instead of grazing the edge. */
	static inline var EDGE_COST = 60;
	/** Cost near the spot mobs come out of (a cave or spawner), so the route does not lead you to them. */
	static inline var SPAWNER_COST = 120;
	static inline var SPAWNER_RADIUS = 170.0;
	/** How far around the exit counts as "at the exit". */
	static inline var EXIT_REACH = 220.0;
	/** How far the exit's own frame or gate reaches (the only wall the exit spot may sit behind). */
	static inline var EXIT_FRAME = 90.0;
	/** Extra room kept around a spike trap's shape. */
	static inline var TRAP_GAP = 25.0;
	public var trapsMarked(default, null) = 0;
	/** Where mobs come out, set by Main before the build reaches the circles. */
	public var spawnPoints:Array<Array<Float>> = [];
	/** Harmless things worth walking around when it is cheap (Smashable Spikes). */
	public var softSpots:Array<Array<Float>> = [];
	/** Extra cost one and two cells from a wall: the route keeps off walls and swings wide round corners. */
	static inline var NEAR_WALL_COST = 14;
	/** How far in, at most, one rounding pass cuts a corner. */
	static inline var CURVE_REACH = 70.0;
	static inline var NEAR_WALL_COST_2 = 5;
	static inline var BLOCKED = 1;

	public var ready(default, null) = false;
	/**
	 * Cost of the cells one and two away from a wall. Battleheim only: higher, so the line keeps about a cell
	 * further off walls (the hero caught on tree trunks / snow-ridge tips it passed right beside, 13 Dec).
	 * Every other dungeon keeps 14 and 5.
	 */
	var nearCost = NEAR_WALL_COST;
	var nearCost2 = NEAR_WALL_COST_2;
	public var wideWalls(default, null) = false;

	var floor:DistributedDungeonFloor;
	var left:Float;
	var top:Float;
	public var step(default, null):Float;
	var width:Int;
	var height:Int;
	var blocked:Array<Int> = [];
	var extra:Array<Int> = [];
	var dist:Array<Int> = [];

	// Building state: 0 = walls, 1 = wall margin, 2 = circles, 3 = distances, 4 = done.
	var phase = 0;
	var body:Null<B2Body>;
	var marginCursor = 0;
	var zones:Array<Dynamic>;
	var goal = -1;
	var goalLeft = Math.NaN;
	var goalTop = Math.NaN;
	var marginRound = 0;
	var cellCount = 0;
	var tiles:Array<PathTile>;
	var tileCursor = 0;
	var buckets:Array<Array<Int>> = [];
	static var bucketPool:Array<Array<Array<Int>>> = [];
	var bucketAt = 0;
	var pending = 0;

	public function new(floor:DistributedDungeonFloor, tiles:Array<PathTile>, zones:Array<Dynamic>, goalX:Float, goalY:Float) {
		try {
			var node:Dynamic = Reflect.getProperty(floor, "gmMapNode");
			var name:String = node == null ? null : Reflect.getProperty(node, "Name");
			if (name != null && name.indexOf("Battleheim") >= 0) {
				wideWalls = true;
				nearCost = 40;
				nearCost2 = 14;
			}
		} catch (error:Dynamic) {}
		this.floor = floor;
		this.zones = zones;
		left = Math.POSITIVE_INFINITY;
		top = left;
		var right = Math.NEGATIVE_INFINITY;
		var bottom = right;
		for (t in tiles) {
			left = Math.min(left, t.x);
			top = Math.min(top, t.y);
			right = Math.max(right, t.x + TILE_SIZE);
			bottom = Math.max(bottom, t.y + TILE_SIZE);
		}
		// Fine enough that the open gap at the end of a spike row (often under 100 wide) survives: with the
		// old 40-70 wide cells the wall edge and the spike circles filled it, and the line cut through the row.
		step = Math.max(28, Math.max(right - left, bottom - top) / 240);
		width = Std.int(Math.ceil((right - left) / step));
		height = Std.int(Math.ceil((bottom - top) / step));
		this.tiles = tiles;
		cellCount = width * height;
		goal = cellAt(goalX, goalY);
		// The exit's own room: the line must arrive from inside it, not from the room behind the gate.
		for (t in tiles)
			if (goalX >= t.x && goalX < t.x + TILE_SIZE && goalY >= t.y && goalY < t.y + TILE_SIZE) {
				goalLeft = t.x;
				goalTop = t.y;
			}
		// The grid is set up a slice at a time in work(), so starting a build never holds up a frame.
		phase = -1;
		body = floor.box2DWorld == null ? null : floor.box2DWorld.GetBodyList();
	}

	/**
	 * Opens a room's cells, then walls off its closed sides. The game only builds a room's real walls when
	 * you come near, so this outline keeps the path out of the gaps between rooms until then. A boss arena
	 * spanning several tiles can list no open side at all and still be open: those keep their sides open.
	 */
	function openRoom(t:PathTile):Void {
		var c0 = Std.int(Math.max(0, Math.floor((t.x - left) / step)));
		var r0 = Std.int(Math.max(0, Math.floor((t.y - top) / step)));
		var c1 = Std.int(Math.min(width - 1, Math.ceil((t.x + TILE_SIZE - left) / step) - 1));
		var r1 = Std.int(Math.min(height - 1, Math.ceil((t.y + TILE_SIZE - top) / step) - 1));
		for (cy in r0...r1 + 1)
			for (cx in c0...c1 + 1)
				blocked[cy * width + cx] = 0;
		// Sides between rooms are left to the real walls: guessing them from the room's exit list cut
		// big rooms (Dino Park) into pieces with no way out, which hid the line.

	}

	/** Does some building, for about `budget` seconds. */
	/** Timing only (0.3.85): set when one piece of work took over 15 ms; Main logs it and clears it. */
	public var slowNote = "";

	public function work(budget:Float):Void {
		var end = haxe.Timer.stamp() + budget;
		while (!ready && haxe.Timer.stamp() < end) {
			var pieceStart = haxe.Timer.stamp();
			var pieceWas = phase;
			workPiece();
			var pieceMs = (haxe.Timer.stamp() - pieceStart) * 1000;
			if (pieceMs > 15 && slowNote == "")
				slowNote = "rebuild phase " + pieceWas + " piece took " + Math.round(pieceMs) + " ms" + (pieceWas == 2 ? " (standing-spike shapes " + Math.round(tStanding) + " ms)" : pieceWas == -1 ? " (room " + tileCursor + " of " + tiles.length + ")" : "");
		}
	}

	var tStanding = 0.;

	function workPiece():Void {
		{
			switch (phase) {
				case -1:
					if (blocked.length < cellCount) {
						var stop = Std.int(Math.min(cellCount, blocked.length + 4000));
						// Outside every room is solid until a room says otherwise.
						for (i in blocked.length...stop) {
							blocked.push(BLOCKED);
							extra.push(0);
							dist.push(-1);
						}
					} else if (tileCursor < tiles.length) {
						openRoom(tiles[tileCursor]);
						tileCursor++;
					} else
						phase = 0;
				case 0:
					if (body == null) {
						phase = 1;
						return;
					}
					markBody(body);
					body = body.GetNext();
				case 1:
					// Wall gap, in two light sweeps over walkable cells only (most of the map is wall, and
					// looking around every wall cell was what made the game lag): first the cells touching
					// a wall, then the cells touching those.
					var stop = Std.int(Math.min(blocked.length, marginCursor + 1500));
					for (i in marginCursor...stop) {
						if (blocked[i] == BLOCKED || extra[i] >= nearCost2)
							continue;
						var cx = i % width;
						var cy = Std.int(i / width);
						var hit = false;
						for (dy in -1...2) {
							for (dx in -1...2) {
								var nx = cx + dx;
								var ny = cy + dy;
								if (nx < 0 || ny < 0 || nx >= width || ny >= height)
									continue;
								var j = ny * width + nx;
								if (marginRound == 0 ? blocked[j] == BLOCKED : (blocked[j] != BLOCKED && extra[j] == nearCost)) {
									hit = true;
									break;
								}
							}
							if (hit)
								break;
						}
						if (hit)
							extra[i] = marginRound == 0 ? nearCost + 1 : nearCost2;
					}
					marginCursor = stop;
					if (marginCursor >= blocked.length) {
						if (marginRound == 0) {
							// Settle this round's marks so the next round can see them.
							for (i in 0...extra.length)
								if (extra[i] == nearCost + 1)
									extra[i] = nearCost;
							marginRound = 1;
							marginCursor = 0;
						} else
							phase = 2;
					}
				case 2:
					// Spike circles are marked at their real size (no half-cell padding, a thinner edge band), so the
					// open gap beside the end of a spike row stays usable instead of looking sealed.
					for (z in zones)
						if (z.noCost == true)
							continue;
						else if (z.spike == true)
							markCircle(z.x, z.y, z.radius + SPIKE_REACH + step, EDGE_COST, 0);
						else
							markCircle(z.x, z.y, z.radius + HERO_RADIUS + step * 3, EDGE_COST, 0);
					for (p in spawnPoints)
						markCircle(p[0], p[1], SPAWNER_RADIUS, SPAWNER_COST);
					for (p in softSpots)
						markCircle(p[0], p[1], 40 + HERO_RADIUS, EDGE_COST, 0);
					var ts = haxe.Timer.stamp();
					markStandingSolids();
					tStanding = (haxe.Timer.stamp() - ts) * 1000;
					for (z in zones)
						if (z.noCost == true)
							continue;
						else if (z.spike == true)
							markCircle(z.x, z.y, z.radius + (z.standing == true ? (z.nordic == true ? STANDING_REACH_SMALL : z.solid == true ? SPIKE_REACH : STANDING_REACH) : SPIKE_REACH), z.standing == true ? SPIKE_UP_COST : SPIKE_COST, 0);
						else
							markCircle(z.x, z.y, z.radius + HERO_RADIUS, z.spawns ? SPAWN_COST : TRAP_COST, 0);
					if (goal < 0) {
						phase = 4;
						ready = true;
						return;
					}
					// The exit often sits inside its own frame or gate, which counts as wall: start from every
					// open cell near it, not only the exact spot, so it is never sealed off.
					blocked[goal] = 0;
					// Reuses an empty set of buckets from an earlier route (0.3.86): making 16384 new lists on every
					// rebuild left a lot of litter, and the game's clean-up of it froze a frame now and then.
					if (bucketPool.length > 0)
						buckets = bucketPool.pop();
					else
						for (i in 0...16384)
							buckets.push([]);
					var gx = goal % width;
					var gy = Std.int(goal / width);
					var reach = Std.int(Math.ceil(EXIT_REACH / step));
					pending = 0;
					// Spread out from the exit without crossing walls (only the exit's own frame, right next
					// to it, may be crossed), so open ground behind a nearby wall never counts as the exit.
					var frame = Std.int(Math.ceil(EXIT_FRAME / step));
					var seen = new Map<Int, Bool>();
					var queue = [goal];
					seen.set(goal, true);
					var outside:Array<Int> = [];
					while (queue.length > 0) {
						var c = queue.shift();
						var cx = c % width - gx;
						var cy = Std.int(c / width) - gy;
						if (blocked[c] != BLOCKED) {
							// Open ground behind the gate, in the next room (Battleheim floor 17: the line went into
							// the back of the stone head), is kept aside and used only if the exit's room has none.
							var px = left + (c % width + 0.5) * step;
							var py = top + (Std.int(c / width) + 0.5) * step;
							if (!Math.isNaN(goalLeft) && (px < goalLeft || py < goalTop || px >= goalLeft + TILE_SIZE || py >= goalTop + TILE_SIZE))
								outside.push(c);
							else {
								dist[c] = 0;
								buckets[0].push(c);
								pending++;
							}
						} else if (cx * cx + cy * cy > frame * frame)
							continue;
						for (n in [c - 1, c + 1, c - width, c + width]) {
							if (n < 0 || n >= blocked.length || seen.exists(n))
								continue;
							if ((n == c - 1 && c % width == 0) || (n == c + 1 && n % width == 0))
								continue;
							var nx = n % width - gx;
							var ny = Std.int(n / width) - gy;
							if (nx * nx + ny * ny > reach * reach)
								continue;
							seen.set(n, true);
							queue.push(n);
						}
					}
					if (pending == 0)
						for (c in outside) {
							dist[c] = 0;
							buckets[0].push(c);
							pending++;
						}
					phase = 3;
				case 3:
					spread(200);
				default:
					ready = true;
			}
		}
	}

	/** Dial's algorithm: costs are small whole numbers, so a ring of buckets stands in for a heap. */
	function spread(count:Int):Void {
		for (_ in 0...count) {
			if (pending == 0) {
				phase = 4;
				ready = true;
				// Every list is empty now (each cell put in was taken out), so the set can be reused.
				if (bucketPool.length < 2)
					bucketPool.push(buckets);
				buckets = [];
				return;
			}
			var bucket = buckets[bucketAt % 16384];
			while (bucket.length == 0) {
				bucketAt++;
				bucket = buckets[bucketAt % 16384];
			}
			var cell = bucket.pop();
			pending--;
			if (dist[cell] != bucketAt)
				continue;
			var cx = cell % width;
			var cy = Std.int(cell / width);
			for (dy in -1...2)
				for (dx in -1...2) {
					if (dx == 0 && dy == 0)
						continue;
					var nx = cx + dx;
					var ny = cy + dy;
					if (nx < 0 || ny < 0 || nx >= width || ny >= height)
						continue;
					var next = ny * width + nx;
					if (blocked[next] == BLOCKED)
						continue;
					// No cutting a wall's corner diagonally.
					if (dx != 0 && dy != 0 && (blocked[cy * width + nx] == BLOCKED || blocked[ny * width + cx] == BLOCKED))
						continue;
					var cost = (dx != 0 && dy != 0 ? 14 : 10) + extra[next];
					var total = bucketAt + cost;
					if (dist[next] < 0 || total < dist[next]) {
						dist[next] = total;
						buckets[total % 16384].push(next);
						pending++;
					}
				}
		}
	}

	/** Why the last `route` came back empty, for the log. */
	public var missReason(default, null) = "";

	/** The way from a spot to the exit, as world points, up to `steps` cells long; empty when there is none. */
	public function route(x:Float, y:Float, steps:Int):Array<Array<Float>> {
		var out:Array<Array<Float>> = [];
		missReason = "";
		if (!ready) {
			missReason = "still working out the route";
			return out;
		}
		var cell = cellAt(x, y);
		if (cell < 0) {
			missReason = "you are outside the floor's rooms";
			return out;
		}
		if (dist[cell] < 0)
			cell = nearestReached(cell);
		if (cell < 0) {
			var reached = 0;
			for (d in dist)
				if (d >= 0)
					reached++;
			missReason = "no way to the exit from here on the map (" + (blocked[cellAt(x, y)] == BLOCKED ? "spot counts as wall" : "cut off") + "; "
				+ reached + " of " + dist.length + " cells lead to the exit)";
			return out;
		}
		for (_ in 0...steps) {
			out.push([left + (cell % width + 0.5) * step, top + (Std.int(cell / width) + 0.5) * step]);
			// Any open spot by the exit (on the exit's side of the walls) counts as reached.
			if (dist[cell] == 0) {
				break;
			}
			var best = -1;
			var bestDist = dist[cell];
			for (next in neighbours(cell))
				if (dist[next] >= 0 && dist[next] < bestDist && !cutsCorner(cell, next)) {
					best = next;
					bestDist = dist[next];
				}
			if (best < 0) {
				missReason = "the route stopped short of the exit";
				break;
			}
			cell = best;
		}
		if (out.length < 2 && missReason == "")
			missReason = "you are right by the exit";
		return out;
	}

	/**
	 * The route made smooth: corners that a straight line can skip safely are skipped (never through a
	 * wall, a circle or closer to a wall than the route went), then the remaining bends are rounded off.
	 */
	/** Timing only (0.3.84): how long the last smoothRoute's three steps took, in ms. Changes nothing. */
	public var tRoute = 0.;
	public var tStraight = 0.;
	public var tRound = 0.;

	public function smoothRoute(x:Float, y:Float, steps:Int):Array<Array<Float>> {
		var t0 = haxe.Timer.stamp();
		var raw = route(x, y, steps);
		var t1 = haxe.Timer.stamp();
		tRoute = (t1 - t0) * 1000;
		tStraight = 0;
		tRound = 0;
		if (raw.length < 3)
			return raw;
		// 1. Straighten: from each kept point, jump to the furthest later point in clear view.
		var kept:Array<Array<Float>> = [raw[0]];
		var at = 0;
		while (at < raw.length - 1) {
			var next = at + 1;
			// Looks a limited way ahead: checking every later point each time was slow on long routes.
			var probe = Std.int(Math.min(raw.length - 1, at + 24));
			while (probe > at + 1) {
				if (clearLine(raw[at], raw[probe]))
					break;
				probe--;
			}
			next = probe;
			kept.push(raw[next]);
			at = next;
		}
		var t2 = haxe.Timer.stamp();
		tStraight = (t2 - t1) * 1000;
		// 2. Round off: every bend becomes a curve. Each pass cuts the corner a little way in on both
		// sides (a quarter of the shorter side, at most CURVE_REACH); four passes make it smooth. The
		// route already keeps a gap from walls, so a curve this small stays clear of them.
		var points = kept;
		for (pass in 0...4) {
			if (points.length < 3)
				break;
			var round:Array<Array<Float>> = [points[0]];
			for (i in 1...points.length - 1) {
				var a = points[i - 1];
				var b = points[i];
				var c = points[i + 1];
				var ab = Math.sqrt((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]));
				var bc = Math.sqrt((c[0] - b[0]) * (c[0] - b[0]) + (c[1] - b[1]) * (c[1] - b[1]));
				if (ab < 0.5 || bc < 0.5) {
					round.push(b);
					continue;
				}
				var cut = Math.min(Math.min(ab, bc) * 0.25, CURVE_REACH);
				var q = [b[0] + (a[0] - b[0]) * cut / ab, b[1] + (a[1] - b[1]) * cut / ab];
				var r = [b[0] + (c[0] - b[0]) * cut / bc, b[1] + (c[1] - b[1]) * cut / bc];
				// A curve may hug walls a little, but never cut into a circle the corner stayed out of.
				if (curveEntersCircle(b, q, r)) {
					round.push(b);
					continue;
				}
				round.push(q);
				round.push(r);
			}
			round.push(points[points.length - 1]);
			points = round;
		}
		tRound = (haxe.Timer.stamp() - t2) * 1000;
		return points;
	}

	/** True when a hero walking straight from a to b would touch a real wall (centre line and both sides). */
	function wideWallHit(a:Array<Float>, b:Array<Float>):Bool {
		var dx = b[0] - a[0];
		var dy = b[1] - a[1];
		var l = Math.sqrt(dx * dx + dy * dy);
		if (l < 1)
			return false;
		var nx = -dy / l * (HERO_RADIUS - 4);
		var ny = dx / l * (HERO_RADIUS - 4);
		var now = haxe.Timer.stamp();
		if (wallShapes == null || now - wallShapesAt > 2) {
			wallShapesAt = now;
			buildWallShapes();
		}
		var minX = Math.min(a[0], b[0]) - HERO_RADIUS;
		var maxX = Math.max(a[0], b[0]) + HERO_RADIUS;
		var minY = Math.min(a[1], b[1]) - HERO_RADIUS;
		var maxY = Math.max(a[1], b[1]) + HERO_RADIUS;
		for (w in wallShapes) {
			if (w.x1 < minX || w.x0 > maxX || w.y1 < minY || w.y0 > maxY)
				continue;
			for (side in 0...3) {
				var ox = side == 0 ? 0 : side == 1 ? nx : -nx;
				var oy = side == 0 ? 0 : side == 1 ? ny : -ny;
				var ax = a[0] + ox;
				var ay = a[1] + oy;
				var bx = b[0] + ox;
				var by = b[1] + oy;
				if (w.xs == null) {
					var ex = bx - ax;
					var ey = by - ay;
					var len = ex * ex + ey * ey;
					var t = len == 0 ? 0 : Math.max(0, Math.min(1, ((w.cx - ax) * ex + (w.cy - ay) * ey) / len));
					var px = ax + ex * t - w.cx;
					var py = ay + ey * t - w.cy;
					if (px * px + py * py < w.r * w.r)
						return true;
				} else {
					var j = w.xs.length - 1;
					for (k in 0...w.xs.length) {
						if (crossing(ax, ay, bx, by, w.xs[j], w.ys[j], w.xs[k], w.ys[k]) != null)
							return true;
						j = k;
					}
				}
			}
		}
		return false;
	}

	var wallShapes:Array<{xs:Array<Float>, ys:Array<Float>, cx:Float, cy:Float, r:Float, x0:Float, y0:Float, x1:Float, y1:Float}>;
	var wallShapesAt = 0.;

	/** The game's walls as plain shapes (same rules as wallHit), so the hero-wide shortcut test stays cheap. */
	function buildWallShapes():Void {
		wallShapes = [];
		if (floor.box2DWorld == null)
			return;
		var b:B2Body = floor.box2DWorld.GetBodyList();
		while (b != null) {
			if (b.IsActive()) {
				var data = b.GetUserData();
				var npc:NPCGameObject = data == null || floor.remoteActors == null ? null : Std.downcast(floor.remoteActors.itemFor(data), NPCGameObject);
				var skip = (b.GetType() != 0 && (npc == null || !npc.isProp) && !looseWall(floor, b))
					|| (npc != null && npc.gmNpc != null
					&& (npc.gmNpc.Species == "DOOR" || npc.gmNpc.Species == "TRAP" || (npc.isProp && npc.gmNpc.IsAttackable)));
				var f:B2Fixture = skip ? null : b.GetFixtureList();
				while (f != null) {
					var bits = f.GetFilterData().categoryBits;
					if (!f.IsSensor() && ((bits & DBGlobal.B2D_ENVIRONMENT_MASK) != 0
						|| (npc != null && npc.isProp && !npc.isNavigable && bits != DBGlobal.B2D_COMBAT_MASK))) {
						var circle = Std.downcast(f.GetShape(), B2CircleShape);
						if (circle != null) {
							var c = b.GetWorldPoint(circle.GetLocalPosition());
							var r = circle.GetRadius() * 50 - 3;
							if (r > 0)
								wallShapes.push({xs: null, ys: null, cx: c.x * 50, cy: c.y * 50, r: r,
									x0: c.x * 50 - r, y0: c.y * 50 - r, x1: c.x * 50 + r, y1: c.y * 50 + r});
						} else {
							var polygon = Std.downcast(f.GetShape(), B2PolygonShape);
							if (polygon != null && polygon.GetVertexCount() >= 2) {
								var xs:Array<Float> = [];
								var ys:Array<Float> = [];
								var vertices = polygon.GetVertices();
								for (i in 0...polygon.GetVertexCount()) {
									var p = b.GetWorldPoint(cast vertices[i]);
									xs.push(p.x * 50);
									ys.push(p.y * 50);
								}
								var w = {xs: xs, ys: ys, cx: 0., cy: 0., r: 0., x0: xs[0], y0: ys[0], x1: xs[0], y1: ys[0]};
								for (i in 1...xs.length) {
									w.x0 = Math.min(w.x0, xs[i]);
									w.x1 = Math.max(w.x1, xs[i]);
									w.y0 = Math.min(w.y0, ys[i]);
									w.y1 = Math.max(w.y1, ys[i]);
								}
								wallShapes.push(w);
							}
						}
					}
					f = f.GetNext();
				}
			}
			b = b.GetNext();
		}
	}

	function curveEntersCircle(corner:Array<Float>, q:Array<Float>, r:Array<Float>):Bool {
		var limit = Std.int(Math.max(costAt(corner[0], corner[1]), EDGE_COST - 1));
		var dx = r[0] - q[0];
		var dy = r[1] - q[1];
		var samples = Std.int(Math.ceil(Math.sqrt(dx * dx + dy * dy) / (step * 0.2))) + 1;
		for (k in 0...samples + 1) {
			var t = k / samples;
			var cell = cellAt(q[0] + dx * t, q[1] + dy * t);
			if (cell < 0 || blocked[cell] == BLOCKED || extra[cell] > limit)
				return true;
		}
		return false;
	}

	/** A straight walk between two points that touches no wall and costs no more than its ends do. */
	/** Checks of the faster clearLine against the old one (0.3.86): how many, and how many disagreed. */
	public var sameChecks = 0;
	public var sameMisses = 0;
	var clearCalls = 0;

	function clearLine(a:Array<Float>, b:Array<Float>):Bool {
		var fast = clearLineFast(a, b);
		// Every 16th call also asks the old way, so any difference shows in the log.
		if (++clearCalls % 16 == 0) {
			sameChecks++;
			if (clearLineOld(a, b) != fast)
				sameMisses++;
		}
		return fast;
	}

	/**
	 * Same answer as clearLineOld, found sooner: it looks at the same sample spots, but every 4th spot
	 * first, so a wall (several spots wide) is usually found after a quarter of the work. A line is
	 * clear only if every spot is clear, so the order of looking cannot change the answer.
	 */
	function clearLineFast(a:Array<Float>, b:Array<Float>):Bool {
		var limit = Std.int(Math.max(Math.max(costAt(a[0], a[1]), costAt(b[0], b[1])), nearCost2));
		var dx = b[0] - a[0];
		var dy = b[1] - a[1];
		var length = Math.sqrt(dx * dx + dy * dy);
		var samples = Std.int(Math.ceil(length / (step * 0.2)));
		var k = 4;
		while (k < samples) {
			var t = k / samples;
			var cell = cellAt(a[0] + dx * t, a[1] + dy * t);
			if (cell < 0 || blocked[cell] == BLOCKED || extra[cell] > limit)
				return false;
			k += 4;
		}
		for (k in 1...samples) {
			if (k % 4 == 0)
				continue;
			var t = k / samples;
			var cell = cellAt(a[0] + dx * t, a[1] + dy * t);
			if (cell < 0 || blocked[cell] == BLOCKED || extra[cell] > limit)
				return false;
		}
		return true;
	}

	function clearLineOld(a:Array<Float>, b:Array<Float>):Bool {
		// A shortcut may pass a little closer to walls than the route did, but never right against one.
		var limit = Std.int(Math.max(Math.max(costAt(a[0], a[1]), costAt(b[0], b[1])), nearCost2));
		var dx = b[0] - a[0];
		var dy = b[1] - a[1];
		var length = Math.sqrt(dx * dx + dy * dy);
		var samples = Std.int(Math.ceil(length / (step * 0.2)));
		for (k in 1...samples) {
			var t = k / samples;
			var cell = cellAt(a[0] + dx * t, a[1] + dy * t);
			if (cell < 0 || blocked[cell] == BLOCKED || extra[cell] > limit)
				return false;
		}
		return true;
	}

	/** Is this cell next to a wall cell (one of its eight neighbours)? */
	function touchesWall(cell:Int):Bool {
		var cx = cell % width;
		var cy = Std.int(cell / width);
		for (dy in -1...2)
			for (dx in -1...2) {
				var nx = cx + dx;
				var ny = cy + dy;
				if (nx >= 0 && ny >= 0 && nx < width && ny < height && blocked[ny * width + nx] == BLOCKED)
					return true;
			}
		return false;
	}

	public function costAt(x:Float, y:Float):Int {
		var cell = cellAt(x, y);
		return cell < 0 ? 0 : extra[cell];
	}

	/** Whether a world spot costs extra (inside a circle), so the line there can be coloured as a warning. */
	/** 0.3.88: right next to a wall (the first wall ring) or in any circle: the line redraws more often here. */
	public function tight(x:Float, y:Float):Bool {
		var cell = cellAt(x, y);
		return cell >= 0 && extra[cell] >= nearCost;
	}

	public function risky(x:Float, y:Float):Bool {
		var cell = cellAt(x, y);
		return cell >= 0 && extra[cell] >= SPAWN_COST;
	}

	/** What kind of circle a spot is inside ("a trap" or "a mob circle"), or "" when none. */
	public function riskWhat(x:Float, y:Float):String {
		var cell = cellAt(x, y);
		if (cell < 0)
			return "";
		if (extra[cell] >= TRAP_COST) {
			// Spike tiles are told apart from other traps, so the log shows where the line runs into spikes.
			for (z in zones)
				if (z.spike == true && z.noCost != true) {
					var r:Float = z.radius + SPIKE_REACH;
					var zx:Float = z.x;
					var zy:Float = z.y;
					if ((x - zx) * (x - zx) + (y - zy) * (y - zy) <= r * r)
						return "spikes";
				}
			return "a trap";
		}
		return extra[cell] >= SPAWN_COST ? "a mob circle" : "";
	}

	/** A diagonal step between two cells that squeezes past a wall corner (the same rule the build uses). */
	function cutsCorner(a:Int, b:Int):Bool {
		var ax = a % width;
		var ay = Std.int(a / width);
		var bx = b % width;
		var by = Std.int(b / width);
		return ax != bx && ay != by && (blocked[ay * width + bx] == BLOCKED || blocked[by * width + ax] == BLOCKED);
	}

	/**
	 * The nearest cell that leads to the exit, from a spot the map thinks is cut off. First looks through open
	 * cells only (no hopping a wall: the line went straight through a Battleheim snow ridge, 13 Dec 18:49);
	 * only when that finds nothing, the nearest one in any direction as before.
	 */
	function nearestReached(cell:Int):Int {
		var seen = new Map<Int, Bool>();
		var queue = [cell];
		seen.set(cell, true);
		var head = 0;
		while (head < queue.length && head < 300) {
			var c = queue[head++];
			if (dist[c] >= 0)
				return c;
			for (n in neighbours(c))
				if (!seen.exists(n) && blocked[n] != BLOCKED && !cutsCorner(c, n)) {
					seen.set(n, true);
					queue.push(n);
				}
		}
		return nearestReachedAny(cell);
	}

	function nearestReachedAny(cell:Int):Int {
		var cx = cell % width;
		var cy = Std.int(cell / width);
		for (r in 1...9)
			for (dy in -r...r + 1)
				for (dx in -r...r + 1) {
					var nx = cx + dx;
					var ny = cy + dy;
					if (nx >= 0 && ny >= 0 && nx < width && ny < height && dist[ny * width + nx] >= 0)
						return ny * width + nx;
				}
		return -1;
	}

	/**
	 * The (up to 8) cells around a cell, in the same order as always. 0.3.87: one list is reused instead of
	 * a new one per call (the line asked for it ~140 times per redraw, and the game paused to clear the
	 * litter). Callers only loop over it before asking again, so reusing it is safe.
	 */
	var nbuf:Array<Int> = [];

	function neighbours(cell:Int):Array<Int> {
		var out = nbuf;
		out.resize(0);
		var cx = cell % width;
		var cy = Std.int(cell / width);
		for (dy in -1...2)
			for (dx in -1...2) {
				if (dx == 0 && dy == 0)
					continue;
				var nx = cx + dx;
				var ny = cy + dy;
				if (nx >= 0 && ny >= 0 && nx < width && ny < height)
					out.push(ny * width + nx);
			}
		return out;
	}

	function cellAt(x:Float, y:Float):Int {
		var cx = Std.int(Math.floor((x - left) / step));
		var cy = Std.int(Math.floor((y - top) / step));
		if (cx < 0 || cy < 0 || cx >= width || cy >= height)
			return -1;
		return cy * width + cx;
	}

	function markCircle(x:Float, y:Float, radius:Float, cost:Int, pad:Float = 0.5):Void {
		var r = radius + step * pad;
		var x0 = Std.int(Math.max(0, Math.floor((x - r - left) / step)));
		var x1 = Std.int(Math.min(width - 1, Math.floor((x + r - left) / step)));
		var y0 = Std.int(Math.max(0, Math.floor((y - r - top) / step)));
		var y1 = Std.int(Math.min(height - 1, Math.floor((y + r - top) / step)));
		for (cy in y0...y1 + 1)
			for (cx in x0...x1 + 1) {
				var px = left + (cx + 0.5) * step - x;
				var py = top + (cy + 0.5) * step - y;
				if (px * px + py * py <= r * r) {
					var i = cy * width + cx;
					if (extra[i] < cost)
						extra[i] = cost;
				}
			}
	}

	/** How many raised-spike solid shapes were read from the game for this route. */
	public var standingSolids = 0;

	/**
	 * Raised spikes are solid in the game through their own collision shapes, switched on while they are up.
	 * Barrows spikes (not Nordic): those real shapes, widened by a bit less than a hero, cost like standing
	 * spikes, and the spike's circle then only gets the small margin. The fixed wide margin (36) closed
	 * gaps players walk through (floor 5 pen, 13 Dec 15:37) while the real shape still seals too-narrow ones.
	 * Zones with no shape found keep the wide margin.
	 */
	function markStandingSolids():Void {
		standingSolids = 0;
		for (z in zones)
			z.solid = false;
		if (floor.box2DWorld == null || floor.remoteActors == null)
			return;
		var reach = HERO_RADIUS * 0.75;
		var b = floor.box2DWorld.GetBodyList();
		while (b != null) {
			var body = b;
			b = b.GetNext();
			if (!body.IsActive())
				continue;
			var data = body.GetUserData();
			if (data == null)
				continue;
			var npc:NPCGameObject = Std.downcast(floor.remoteActors.itemFor(data), NPCGameObject);
			if (npc == null || npc.gmNpc == null || npc.gmNpc.Species != "TRAP" || Reflect.getProperty(npc, "triggerState") != true)
				continue;
			var nx:Float = Reflect.getProperty(npc, "positionX");
			var ny:Float = Reflect.getProperty(npc, "positionY");
			var owners:Array<Dynamic> = [];
			for (z in zones)
				if (z.spike == true && z.standing == true && z.nordic != true && z.noCost != true) {
					var zx:Float = z.ox != null ? z.ox : z.x;
					var zy:Float = z.oy != null ? z.oy : z.y;
					if ((zx - nx) * (zx - nx) + (zy - ny) * (zy - ny) < 80 * 80)
						owners.push(z);
				}
			if (owners.length == 0)
				continue;
			var f:B2Fixture = body.GetFixtureList();
			while (f != null) {
				if (!f.IsSensor() && f.GetFilterData().categoryBits != DBGlobal.B2D_COMBAT_MASK) {
					for (z in owners)
						z.solid = true;
					var polygon = Std.downcast(f.GetShape(), B2PolygonShape);
					var circle = Std.downcast(f.GetShape(), B2CircleShape);
					if (circle != null) {
						var p = body.GetWorldPoint(circle.GetLocalPosition());
						markCircle(p.x * 50, p.y * 50, circle.GetRadius() * 50 + reach, SPIKE_UP_COST, 0);
						standingSolids++;
					} else if (polygon != null && polygon.GetVertexCount() > 0) {
						var vertices = polygon.GetVertices();
						var minX = Math.POSITIVE_INFINITY;
						var minY = minX;
						var maxX = Math.NEGATIVE_INFINITY;
						var maxY = maxX;
						for (i in 0...polygon.GetVertexCount()) {
							var p = body.GetWorldPoint(cast vertices[i]);
							minX = Math.min(minX, p.x * 50);
							maxX = Math.max(maxX, p.x * 50);
							minY = Math.min(minY, p.y * 50);
							maxY = Math.max(maxY, p.y * 50);
						}
						markBox(minX - reach, minY - reach, maxX + reach, maxY + reach, SPIKE_UP_COST);
						standingSolids++;
					}
				}
				f = f.GetNext();
			}
		}
	}

	function markBox(x0:Float, y0:Float, x1:Float, y1:Float, cost:Int):Void {
		var c0 = Std.int(Math.max(0, Math.floor((x0 - left) / step)));
		var c1 = Std.int(Math.min(width - 1, Math.floor((x1 - left) / step)));
		var r0 = Std.int(Math.max(0, Math.floor((y0 - top) / step)));
		var r1 = Std.int(Math.min(height - 1, Math.floor((y1 - top) / step)));
		for (cy in r0...r1 + 1)
			for (cx in c0...c1 + 1) {
				var px = left + (cx + 0.5) * step;
				var py = top + (cy + 0.5) * step;
				if (px >= x0 && px <= x1 && py >= y0 && py <= y1) {
					var i = cy * width + cx;
					if (extra[i] < cost)
						extra[i] = cost;
				}
			}
	}

	/** Marks a wall's or solid prop's fixtures as blocked; doors, breakables and traps stay walkable. */
	function markBody(b:B2Body):Void {
		var data = b.GetUserData();
		var npc:NPCGameObject = data == null || floor.remoteActors == null ? null : Std.downcast(floor.remoteActors.itemFor(data), NPCGameObject);
		// Traps count even while switched off (spikes down); everything else only while active.
		if (!b.IsActive() && (npc == null || npc.gmNpc == null || npc.gmNpc.Species != "TRAP"))
			return;
		if (npc != null && npc.gmNpc != null) {
			if (npc.gmNpc.Species == "DOOR")
				return;
			if (npc.gmNpc.Species == "TRAP") {
				// Spikes and other floor traps: walkable, but the route treats them like a trap circle.
				markTrapBody(b);
				return;
			}
			if (npc.isProp && npc.gmNpc.IsAttackable)
				return;
		}
		var f:B2Fixture = b.GetFixtureList();
		while (f != null) {
			if (!f.IsSensor()) {
				var bits = f.GetFilterData().categoryBits;
				var solid = (bits & DBGlobal.B2D_ENVIRONMENT_MASK) != 0
					|| (npc != null && npc.isProp && !npc.isNavigable && bits != DBGlobal.B2D_COMBAT_MASK);
				if (solid)
					markFixture(b, f);
			}
			f = f.GetNext();
		}
	}

	/**
	 * Checks a drawn line against the walls the game has right now (not the map the route was built
	 * from): returns the first spot where the line goes through a wall, or null when it is clear.
	 * Catches walls that loaded after the route was made, and any mistake in the route itself.
	 */
	public var lastHitWhat = "";

	/**
	 * A moving-type body that belongs to no actor but has a wall fixture: map pieces such as Battleheim's
	 * snow banks are built this way (NavCollider bodies are made dynamic), so "moving" alone does not mean
	 * a mob. Floor 6: the line went through one and nothing noticed.
	 */
	public static function looseWall(floor:DistributedDungeonFloor, b:B2Body):Bool {
		if (b.GetType() == 0 || !b.IsActive())
			return false;
		var data = b.GetUserData();
		if (data == null || (floor.remoteActors != null && floor.remoteActors.itemFor(data) != null))
			return false;
		var f:B2Fixture = b.GetFixtureList();
		while (f != null) {
			if (!f.IsSensor() && (f.GetFilterData().categoryBits & DBGlobal.B2D_ENVIRONMENT_MASK) != 0)
				return true;
			f = f.GetNext();
		}
		return false;
	}

	public function wallHit(points:Array<Array<Float>>):Null<Array<Float>> {
		if (points.length < 2 || floor.box2DWorld == null)
			return null;
		var minX = Math.POSITIVE_INFINITY;
		var minY = minX;
		var maxX = Math.NEGATIVE_INFINITY;
		var maxY = maxX;
		for (p in points) {
			minX = Math.min(minX, p[0]);
			maxX = Math.max(maxX, p[0]);
			minY = Math.min(minY, p[1]);
			maxY = Math.max(maxY, p[1]);
		}
		var b:B2Body = floor.box2DWorld.GetBodyList();
		while (b != null) {
			if (b.IsActive()) {
				var data = b.GetUserData();
				var npc:NPCGameObject = data == null || floor.remoteActors == null ? null : Std.downcast(floor.remoteActors.itemFor(data), NPCGameObject);
				// Moving bodies count only when they are props (trees, rocks): mobs and heroes are not walls.
				var skip = (b.GetType() != 0 && (npc == null || !npc.isProp) && !looseWall(floor, b))
					|| (npc != null && npc.gmNpc != null
					&& (npc.gmNpc.Species == "DOOR" || npc.gmNpc.Species == "TRAP" || (npc.isProp && npc.gmNpc.IsAttackable)));
				var f:B2Fixture = skip ? null : b.GetFixtureList();
				while (f != null) {
					var bits = f.GetFilterData().categoryBits;
					if (!f.IsSensor() && ((bits & DBGlobal.B2D_ENVIRONMENT_MASK) != 0
						|| (npc != null && npc.isProp && !npc.isNavigable && bits != DBGlobal.B2D_COMBAT_MASK))) {
						var hit = fixtureHit(b, f, points, minX, minY, maxX, maxY);
						if (hit != null) {
							// What the line ran into, for the log (a map wall, or a prop/NPC by name).
							lastHitWhat = npc != null && npc.gmNpc != null ? Std.string(npc.gmNpc.Constant) : (npc != null ? "a prop" : "a map wall");
							return hit;
						}
					}
					f = f.GetNext();
				}
			}
			b = b.GetNext();
		}
		return null;
	}

	/**
	 * Self-check for walls the line does not know: everything solid on the short stretch (x0,y0)-(x1,y1)
	 * that the wall check skips (not mobs or heroes), described for the log. "" when there is none.
	 * Used when you stand still on the line (stuck): Battleheim floor 9 snow ridge, 13 Dec 15:59.
	 */
	public function missedNear(x0:Float, y0:Float, x1:Float, y1:Float):String {
		if (floor.box2DWorld == null)
			return "";
		// Hero-wide: the centre line and two lines a hero's radius to each side (a body can be stopped by
		// a corner the thin line passes by).
		var dx0 = x1 - x0;
		var dy0 = y1 - y0;
		var l0 = Math.sqrt(dx0 * dx0 + dy0 * dy0);
		var nx0 = l0 < 1 ? 0 : -dy0 / l0 * HERO_RADIUS;
		var ny0 = l0 < 1 ? 0 : dx0 / l0 * HERO_RADIUS;
		var segs = [[[x0, y0], [x1, y1]], [[x0 + nx0, y0 + ny0], [x1 + nx0, y1 + ny0]], [[x0 - nx0, y0 - ny0], [x1 - nx0, y1 - ny0]]];
		var minX = Math.min(x0, x1) - HERO_RADIUS - 1;
		var maxX = Math.max(x0, x1) + HERO_RADIUS + 1;
		var minY = Math.min(y0, y1) - HERO_RADIUS - 1;
		var maxY = Math.max(y0, y1) + HERO_RADIUS + 1;
		var out:Array<String> = [];
		var b:B2Body = floor.box2DWorld.GetBodyList();
		while (b != null && out.length < 6) {
			var data = b.GetUserData();
			var npc:NPCGameObject = data == null || floor.remoteActors == null ? null : Std.downcast(floor.remoteActors.itemFor(data), NPCGameObject);
			var skip = !b.IsActive() || (b.GetType() != 0 && (npc == null || !npc.isProp) && !looseWall(floor, b))
				|| (npc != null && npc.gmNpc != null
				&& (npc.gmNpc.Species == "DOOR" || npc.gmNpc.Species == "TRAP" || (npc.isProp && npc.gmNpc.IsAttackable)));
			var f:B2Fixture = b.GetFixtureList();
			while (f != null) {
				var bits = f.GetFilterData().categoryBits;
				var counted = !skip && !f.IsSensor() && ((bits & DBGlobal.B2D_ENVIRONMENT_MASK) != 0
					|| (npc != null && npc.isProp && !npc.isNavigable && bits != DBGlobal.B2D_COMBAT_MASK));
				// Heroes and mobs (team bits 32/64/128) are not walls; sensors block nothing.
				var touched = false;
				if (!f.IsSensor() && (bits & (32 | 64 | 128)) == 0)
					for (seg in segs)
						if (fixtureHit(b, f, seg, minX, minY, maxX, maxY) != null) {
							touched = true;
							break;
						}
				if (touched) {
					out.push((counted ? "[a wall the line knows] " : "[MISSED] ") + "body type " + b.GetType() + (b.IsActive() ? "" : " inactive") + ", bits " + bits + ", "
						+ (npc == null ? (data == null ? "no owner" : "owner " + Std.string(data)) : (npc.gmNpc != null ? Std.string(npc.gmNpc.Constant) + " " + npc.gmNpc.Species : "npc") + (npc.isProp ? " prop" : "") + (npc.isNavigable ? " navigable" : "") + (npc.gmNpc != null && npc.gmNpc.IsAttackable ? " attackable" : ""))
						+ (looseWall(floor, b) ? ", loose wall" : ""));
					break;
				}
				f = f.GetNext();
			}
			b = b.GetNext();
		}
		// What the route's map says along the way (cell size, cost, walls).
		var cells:Array<String> = [];
		for (k in 0...4) {
			var t = k / 3;
			var px = x0 + (x1 - x0) * t;
			var py = y0 + (y1 - y0) * t;
			var c = cellAt(px, py);
			cells.push(c < 0 ? "off map" : (blocked[c] == BLOCKED ? "WALL" : Std.string(extra[c])));
		}
		return (out.length == 0 ? "nothing solid found" : out.join("; ")) + " | map cells (step " + Std.int(step) + ") along it: " + cells.join(", ");
	}

	function fixtureHit(b:B2Body, f:B2Fixture, points:Array<Array<Float>>, minX:Float, minY:Float, maxX:Float, maxY:Float):Null<Array<Float>> {
		var circle = Std.downcast(f.GetShape(), B2CircleShape);
		if (circle != null) {
			var c = b.GetWorldPoint(circle.GetLocalPosition());
			var cx = c.x * 50;
			var cy = c.y * 50;
			var r = circle.GetRadius() * 50 - 3;
			if (r <= 0 || cx + r < minX || cx - r > maxX || cy + r < minY || cy - r > maxY)
				return null;
			for (i in 0...points.length - 1) {
				var a = points[i];
				var e = points[i + 1];
				var dx = e[0] - a[0];
				var dy = e[1] - a[1];
				var len = dx * dx + dy * dy;
				var t = len == 0 ? 0 : Math.max(0, Math.min(1, ((cx - a[0]) * dx + (cy - a[1]) * dy) / len));
				var px = a[0] + dx * t;
				var py = a[1] + dy * t;
				if ((px - cx) * (px - cx) + (py - cy) * (py - cy) < r * r)
					return [px, py];
			}
			return null;
		}
		var polygon = Std.downcast(f.GetShape(), B2PolygonShape);
		if (polygon == null || polygon.GetVertexCount() < 2)
			return null;
		var xs:Array<Float> = [];
		var ys:Array<Float> = [];
		var vertices = polygon.GetVertices();
		for (i in 0...polygon.GetVertexCount()) {
			var p = b.GetWorldPoint(cast vertices[i]);
			xs.push(p.x * 50);
			ys.push(p.y * 50);
		}
		var pMinX = xs[0];
		var pMaxX = xs[0];
		var pMinY = ys[0];
		var pMaxY = ys[0];
		for (i in 1...xs.length) {
			pMinX = Math.min(pMinX, xs[i]);
			pMaxX = Math.max(pMaxX, xs[i]);
			pMinY = Math.min(pMinY, ys[i]);
			pMaxY = Math.max(pMaxY, ys[i]);
		}
		if (pMaxX < minX || pMinX > maxX || pMaxY < minY || pMinY > maxY)
			return null;
		for (i in 0...points.length - 1) {
			var a = points[i];
			var e = points[i + 1];
			var j = xs.length - 1;
			for (k in 0...xs.length) {
				var hit = crossing(a[0], a[1], e[0], e[1], xs[j], ys[j], xs[k], ys[k]);
				if (hit != null)
					return hit;
				j = k;
			}
		}
		return null;
	}

	/** Where two line pieces properly cross (not just touch at an end), or null. */
	static function crossing(ax:Float, ay:Float, bx:Float, by:Float, cx:Float, cy:Float, dx:Float, dy:Float):Null<Array<Float>> {
		var rx = bx - ax;
		var ry = by - ay;
		var sx = dx - cx;
		var sy = dy - cy;
		var den = rx * sy - ry * sx;
		if (Math.abs(den) < 1e-9)
			return null;
		var t = ((cx - ax) * sy - (cy - ay) * sx) / den;
		var u = ((cx - ax) * ry - (cy - ay) * rx) / den;
		if (t <= 0.02 || t >= 0.98 || u <= 0 || u >= 1)
			return null;
		return [ax + rx * t, ay + ry * t];
	}

	/** Spreads a trap's cost over its whole shape, plus a little gap around it. */
	function markTrapBody(b:B2Body):Void {
		var f:B2Fixture = b.GetFixtureList();
		while (f != null) {
			var polygon = Std.downcast(f.GetShape(), B2PolygonShape);
			var circle = Std.downcast(f.GetShape(), B2CircleShape);
			if (circle != null) {
				var p = b.GetWorldPoint(circle.GetLocalPosition());
				markCircle(p.x * 50, p.y * 50, circle.GetRadius() * 50 + HERO_RADIUS + TRAP_GAP, TRAP_COST);
			} else if (polygon != null && polygon.GetVertexCount() > 0) {
				var vertices = polygon.GetVertices();
				var minX = Math.POSITIVE_INFINITY;
				var minY = minX;
				var maxX = Math.NEGATIVE_INFINITY;
				var maxY = maxX;
				for (i in 0...polygon.GetVertexCount()) {
					var p = b.GetWorldPoint(cast vertices[i]);
					minX = Math.min(minX, p.x * 50);
					maxX = Math.max(maxX, p.x * 50);
					minY = Math.min(minY, p.y * 50);
					maxY = Math.max(maxY, p.y * 50);
				}
				var cx = (minX + maxX) / 2;
				var cy = (minY + maxY) / 2;
				var r = Math.sqrt((maxX - minX) * (maxX - minX) + (maxY - minY) * (maxY - minY)) / 2;
				markCircle(cx, cy, r + HERO_RADIUS + TRAP_GAP, TRAP_COST);
			}
			f = f.GetNext();
		}
		trapsMarked++;
	}

	function markFixture(b:B2Body, f:B2Fixture):Void {
		var polygon = Std.downcast(f.GetShape(), B2PolygonShape);
		var circle = Std.downcast(f.GetShape(), B2CircleShape);
		if (circle != null) {
			var p = b.GetWorldPoint(circle.GetLocalPosition());
			var cx = p.x * 50;
			var cy = p.y * 50;
			var r = circle.GetRadius() * 50;
			fill(cx - r, cy - r, cx + r, cy + r, function(px, py) return (px - cx) * (px - cx) + (py - cy) * (py - cy) <= r * r);
			markLine(cx - r, cy, cx + r, cy);
			markLine(cx, cy - r, cx, cy + r);
			return;
		}
		if (polygon == null || polygon.GetVertexCount() < 3)
			return;
		var xs:Array<Float> = [];
		var ys:Array<Float> = [];
		var vertices = polygon.GetVertices();
		for (i in 0...polygon.GetVertexCount()) {
			var p = b.GetWorldPoint(cast vertices[i]);
			xs.push(p.x * 50);
			ys.push(p.y * 50);
		}
		var minX = xs[0];
		var maxX = xs[0];
		var minY = ys[0];
		var maxY = ys[0];
		for (i in 1...xs.length) {
			minX = Math.min(minX, xs[i]);
			maxX = Math.max(maxX, xs[i]);
			minY = Math.min(minY, ys[i]);
			maxY = Math.max(maxY, ys[i]);
		}
		fill(minX, minY, maxX, maxY, function(px, py) {
			var inside = false;
			var j = xs.length - 1;
			for (i in 0...xs.length) {
				if ((ys[i] > py) != (ys[j] > py) && px < (xs[j] - xs[i]) * (py - ys[i]) / (ys[j] - ys[i]) + xs[i])
					inside = !inside;
				j = i;
			}
			return inside;
		});
		// Thin walls can miss every cell's middle: block every cell the outline passes through too.
		var j = xs.length - 1;
		for (i in 0...xs.length) {
			markLine(xs[j], ys[j], xs[i], ys[i]);
			j = i;
		}
	}

	/** Blocks every cell a straight wall edge passes through. */
	function markLine(x0:Float, y0:Float, x1:Float, y1:Float):Void {
		var dx = x1 - x0;
		var dy = y1 - y0;
		var samples = Std.int(Math.ceil(Math.sqrt(dx * dx + dy * dy) / (step * 0.33))) + 1;
		for (k in 0...samples + 1) {
			var t = k / samples;
			var cell = cellAt(x0 + dx * t, y0 + dy * t);
			if (cell >= 0)
				blocked[cell] = BLOCKED;
		}
	}

	/** Blocks every cell whose centre is inside the shape, plus thin shapes that miss all centres. */
	function fill(x0:Float, y0:Float, x1:Float, y1:Float, inside:Float->Float->Bool):Void {
		var c0 = Std.int(Math.max(0, Math.floor((x0 - left) / step)));
		var c1 = Std.int(Math.min(width - 1, Math.floor((x1 - left) / step)));
		var r0 = Std.int(Math.max(0, Math.floor((y0 - top) / step)));
		var r1 = Std.int(Math.min(height - 1, Math.floor((y1 - top) / step)));
		var any = false;
		for (cy in r0...r1 + 1)
			for (cx in c0...c1 + 1)
				if (inside(left + (cx + 0.5) * step, top + (cy + 0.5) * step)) {
					blocked[cy * width + cx] = BLOCKED;
					any = true;
				}
		if (!any && c1 >= c0 && r1 >= r0) {
			var mid = Std.int((r0 + r1) / 2) * width + Std.int((c0 + c1) / 2);
			if (mid >= 0 && mid < blocked.length)
				blocked[mid] = BLOCKED;
		}
	}
}
