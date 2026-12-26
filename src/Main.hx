package mods.hitboxes_and_reach;

import brain.gameObject.GameObject;
import combat.weapon.ScalingWeaponController;
import combat.weapon.WeaponController;
import combat.weapon.WeaponGameObject;
import dBGlobals.DBGlobal;
import distributedObjects.HeroGameObject;
import distributedObjects.HeroGameObjectOwner;
import distributedObjects.NPCGameObject;
import facade.DBFacade;
import gameMasterDictionary.GMProjectile;
import mods.api.Context;
import mods.api.Dictionaries;
import mods.api.Mod;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.Lib;
import openfl.events.Event;
import openfl.geom.Point;
import openfl.system.Capabilities;
import openfl.ui.Keyboard;
import projectile.ProjectileGameObject;

class Main extends Mod {
	/** Enemy areas further than this from you are off screen, and left out. */
	static inline final NEAR_X = 1200;
	static inline final NEAR_Y = 800;
	/** The game's foreground world layer: it moves with the camera. */
	static inline final WORLD_LAYER = 30;

	var context:Context;
	var prefs:Prefs;
	/** Everything hidden with the key, until it is pressed again. */
	var hidden:Bool = false;
	var facade:DBFacade;
	var hero:HeroGameObjectOwner;
	var allies:Map<String, Ally> = new Map();
	var foes:Map<String, Foe> = new Map();

	var world:Sprite = new Sprite();
	// Bottom to top. Enemies that are not attacking, their farts first, then every attack under way.
	var idleGas:Sprite = new Sprite();
	var idleAreas:Sprite = new Sprite();
	var attacks:Sprite = new Sprite();
	var reachArt:Sprite = new Sprite();
	/** Your reach and its charge outline, cut at walls together. */
	var reachLayer:Sprite = new Sprite();
	/** The edge of your reach, filling while you charge. */
	var outline:Shape = new Shape();
	var bodies:Sprite = new Sprite();
	var bars:Sprite = new Sprite();
	/** The lanes of enemy shots in flight, and the same as shapes, in world units. */
	var lanes:Shape = new Shape();
	var flying:Array<Shape2> = [];
	/** The length of a shot lane in world units this frame, 0 when they are off. */
	var laneUnits:Float = 0;
	/** The mask that cuts your reach at walls. */
	var wallCut:Shape = new Shape();
	var walls:Walls;
	/** Whether the weapon shown is a scroll. */
	var scrollShown:Bool = false;
	/** Whether the weapon shown is stopped by walls. */
	var walled:Bool = false;
	// Where and when the mask was last drawn.
	var cutX:Float = 0;
	var cutY:Float = 0;
	var cutAge:Int = 0;
	/** Where your attack would take you: the dots, placed around the hero. */
	var spot:Sprite = new Sprite();
	var mainDot:Shape = new Shape();
	/** The Long Sword's tap, which dashes the other way. */
	var tapDot:Shape = new Shape();

	var reach:Reach;
	var shapes:Array<Shape2> = [];
	var shapesKey:String = "";
	var moveTo:Array<Float>;
	var tapTo:Array<Float>;
	// The dash being measured.
	var dashKey:String;
	var dashFrom:Array<Float>;
	var dashLeast:Float = 0;
	var dashMost:Float = 0;
	/** When the dash's speed was last seen. */
	var movedAt:Int = 0;
	var before:Array<Float> = [0.0, 0.0];
	var failed:Bool = false;
	override public function init(ctx:Context):Void {
		context = ctx;
		world.mouseEnabled = false;
		world.mouseChildren = false;
		// Drawn as one picture, then made see-through: areas that overlap do not get darker.
		idleGas.cacheAsBitmap = true;
		idleAreas.cacheAsBitmap = true;
		attacks.cacheAsBitmap = true;
		attacks.addChild(lanes);
		// The farts under the purple, so that a Brute's circle stays purple where the fart crosses it.
		world.addChild(idleGas);
		world.addChild(idleAreas);
		// Above every idle area, so that no purple hides an attack.
		world.addChild(attacks);
		reachLayer.addChild(reachArt);
		reachLayer.addChild(outline);
		world.addChild(reachLayer);
		world.addChild(wallCut);
		world.addChild(bodies);
		world.addChild(bars);
		spot.visible = false;
		spot.addChild(mainDot);
		spot.addChild(tapDot);
		world.addChild(spot);
		prefs = new Prefs(ctx, applyPrefs);
		applyPrefs();
		ctx.keys.action("toggle", "Show/hide all", "Hides or shows everything Hitboxes and Reach draws.", Keyboard.F6)
			.onPress(function() { hidden = !hidden; });
		ctx.core.onObjectReady(objectReady);
		ctx.core.onObjectGone(objectGone);
		ctx.overlay.addEventListener(Event.ENTER_FRAME, frame);
	}

	/** Puts the settings on screen, at start and after each change. */
	function applyPrefs():Void {
		reachLayer.visible = prefs.reach;
		reachArt.alpha = prefs.reachAlpha;
		// The charge outline follows the reach's opacity, well above it so that it can just be told apart.
		outline.alpha = Math.min(1, prefs.reachAlpha + 0.45);
		idleGas.alpha = prefs.enemyAlpha;
		idleAreas.alpha = prefs.enemyAlpha;
		attacks.alpha = prefs.enemyAlpha;
		bodies.alpha = prefs.hitboxAlpha;
		drawDot(mainDot);
		drawDot(tapDot);
		// Drawings are only rebuilt when something moves: have them redone in the new colors.
		shapesKey = "";
		for (foe in foes) {
			var entry:Foe = foe;
			entry.redraw();
		}
		for (ally in allies) {
			var entry:Ally = ally;
			entry.body.redraw();
		}
	}

	function drawDot(dot:Shape):Void {
		dot.graphics.clear();
		dot.graphics.beginFill(prefs.youColor);
		dot.graphics.drawCircle(0, 0, 14);
		dot.graphics.endFill();
	}

	override public function ready(ctx:Context):Void {
		facade = cast ctx.core.facade;
		reach = new Reach(facade);
		walls = new Walls(facade);
	}

	override public function dispose():Void {
		if (context != null)
			context.overlay.removeEventListener(Event.ENTER_FRAME, frame);
		if (world.parent != null)
			world.parent.removeChild(world);
		foes = new Map();
		allies = new Map();
		hero = null;
	}

	function objectReady(object:GameObject):Void {
		if (Std.isOfType(object, HeroGameObject)) {
			var ally = new Ally(cast object);
			allies.set(Std.string(object.id), ally);
			bodies.addChild(ally.body.art);
			if (Std.isOfType(object, HeroGameObjectOwner)) {
				hero = cast object;
				shapesKey = "";
			}
		} else if (Std.isOfType(object, NPCGameObject)) {
			var foe = new Foe(cast object, prefs);
			foes.set(Std.string(object.id), foe);
			bodies.addChild(foe.body.art);
			bars.addChild(foe.bar);
		}
	}

	function objectGone(object:GameObject):Void {
		var key:String = Std.string(object.id);
		var ally:Ally = allies.get(key);
		if (ally != null && ally.actor == object) {
			bodies.removeChild(ally.body.art);
			allies.remove(key);
		}
		if (object == hero) {
			hero = null;
			shapes = [];
			shapesKey = "";
			reachArt.removeChildren();
			outline.graphics.clear();
			uncut();
			spot.visible = false;
			flying = [];
			lanes.graphics.clear();
			return;
		}
		var foe:Foe = foes.get(key);
		if (foe == null || foe.npc != object)
			return;
		unlayer(foe);
		bodies.removeChild(foe.body.art);
		bars.removeChild(foe.bar);
		foes.remove(key);
	}

	function frame(_:Event):Void {
		if (facade == null || failed)
			return;
		try {
			update();
		} catch (error:Dynamic) {
			// Logged once: a game update that breaks this must not fill the log every frame.
			failed = true;
			world.visible = false;
			context.log("stopped after an error: " + Std.string(error));
		}
	}

	function update():Void {
		var playing:Bool = hero != null && !hero.isDestroyed;
		world.visible = playing && !hidden;
		// Hidden with the key: nothing is computed either.
		if (!playing || hidden) {
			// A dash half seen must not be measured later.
			dashFrom = null;
			return;
		}
		if (world.parent == null)
			facade.sceneGraphManager.addChild(world, WORLD_LAYER);

		var center = hero.worldCenter;
		watchDash();
		updateReach();
		reachLayer.x = center.x;
		reachLayer.y = center.y;

		var team:Int = hero.team;
		laneUnits = laneLength();
		updateShots(team);
		for (foe in foes) {
			var entry:Foe = foe;
			updateFoe(entry, team, center.x, center.y);
		}
		for (ally in allies) {
			var entry:Ally = ally;
			updateAlly(entry);
		}
	}

	function updateReach():Void {
		var controllers = hero.weaponControllers;
		var index:Int = hero.currentWeaponIndex;
		var controller:WeaponController = controllers != null && index >= 0 && index < controllers.length ? controllers[index] : null;
		// A weapon being charged comes before the one used last.
		if (controllers != null) {
			for (i in 0...controllers.length) {
				var held:WeaponController = controllers[i];
				if (held != null && held.weapon != null && held.weaponDownActive) {
					controller = held;
					index = i;
					break;
				}
			}
		}
		if (controller == null || controller.weapon == null) {
			shapes = [];
			shapesKey = "";
			reachArt.removeChildren();
			outline.graphics.clear();
			uncut();
			spot.visible = false;
			return;
		}
		// Two degrees of aim at a time, so the shape is not rebuilt for every twitch of the mouse.
		var heading:Int = Math.round(hero.inputHeading / 2) * 2;
		var charge:Float = chargeOf(controller);
		var weapon:WeaponGameObject = controller.weapon;
		var key:String = index + ":" + Std.string(weapon.weaponData.Id) + ":" + Std.string(weapon.collisionScale()) + ":"
			+ Std.string(weapon.legendaryModifier != null) + ":" + heading + ":" + charge;
		var changed:Bool = key != shapesKey;
		if (changed) {
			shapesKey = key;
			shapes = reach.read(hero, controller, heading, charge);
			Draw.shapes(reachArt, shapes, prefs.reachColor, Prefs.ORB_COLOR);
		}
		var charged:Bool = chargedAttack(controller);
		var type:String = weapon.weaponData.MasterType;
		if (changed) {
			var part:Float = charged || Reach.isTrap(weapon.weaponData) ? charge : 0;
			Outline.draw(outline.graphics, shapes, part, prefs.reachColor);
		}
		scrollShown = type == "SCROLL_TYPE";
		cutAtWalls(weapon, changed);
		updateSpot(controller, heading, charge, changed);
	}

	/** Masks your reach with what walls leave in sight. Flame Pulse and Meteor Orb go through them. */
	function cutAtWalls(weapon:WeaponGameObject, changed:Bool):Void {
		var constant:String = weapon.weaponData.Constant;
		if (shapes.length == 0 || constant == "HERO_FLAME_PULSE_RUNE"
			|| constant == "HERO_FLAME_METEOR_ORB") {
			uncut();
			return;
		}
		var center = hero.worldCenter;
		var x:Float = center.x;
		var y:Float = center.y;
		wallCut.x = x;
		wallCut.y = y;
		// Drawn again after a step, and now and then for scenery that has been broken.
		if (!changed && walled && Math.abs(x - cutX) < 2 && Math.abs(y - cutY) < 2 && ++cutAge < 10)
			return;
		cutX = x;
		cutY = y;
		cutAge = 0;
		var length:Float = 0;
		for (shape in shapes)
			length = Math.max(length, shape.extent());
		// A little further than the reach, for the outer half of the outline.
		walled = walls.draw(wallCut.graphics, hero, x, y, length + 8);
		reachLayer.mask = walled ? wallCut : null;
	}

	function uncut():Void {
		walled = false;
		reachLayer.mask = null;
		// No longer a mask, it would show.
		wallCut.graphics.clear();
	}

	/** From 0 to 1, in fiftieths, while a chargeable weapon is held, else -1. */
	function chargeOf(controller:WeaponController):Float {
		if (!controller.weaponDownActive || !Std.isOfType(controller, ScalingWeaponController))
			return -1;
		var scaling:ScalingWeaponController = cast controller;
		var total:Float = @:privateAccess scaling.mTotalTime;
		var frames:Float = @:privateAccess scaling.mFramesFinished;
		return total > 0 ? Math.round(Math.min(1, frames / 24 / total) * 50) / 50 : -1;
	}

	/**
	 * How far a dash really goes depends on the game's physics steps: once you have done one, the
	 * distance you covered replaces the estimate.
	 */
	function watchDash():Void {
		var velocity = hero.autoMoveVelocity;
		var speed:Float = velocity == null ? 0 : Math.sqrt(velocity.x * velocity.x + velocity.y * velocity.y);
		var at = hero.position;
		var x:Float = at.x;
		var y:Float = at.y;
		if (speed > 1) {
			// Only the dash the dot stands for: its speed tells it from the tap attacks' steps.
			if (dashFrom == null && reach.legKey != null && Math.abs(speed - reach.legSpeed) < reach.legSpeed * 0.02) {
				dashFrom = [before[0], before[1]];
				dashKey = reach.legKey;
				dashLeast = reach.legLeast;
				dashMost = reach.legMost;
			}
			movedAt = Lib.getTimer();
		// Time, not drawn frames: the last step shows up one game tick late, whatever the frame rate.
		} else if (dashFrom != null && Lib.getTimer() - movedAt >= 150) {
			var dx:Float = x - dashFrom[0];
			var dy:Float = y - dashFrom[1];
			var covered:Float = Math.sqrt(dx * dx + dy * dy);
			dashFrom = null;
			// Much shorter means a wall or an enemy stopped it; a longer later one replaces it.
			var known:Null<Float> = reach.learned.get(dashKey);
			if (covered >= dashLeast && covered <= dashMost && (known == null || covered > known)) {
				reach.learned.set(dashKey, covered);
				shapesKey = "";
			}
		}
		before[0] = x;
		before[1] = y;
	}

	function updateSpot(controller:WeaponController, heading:Float, charge:Float, changed:Bool):Void {
		var center = hero.worldCenter;
		var shot:GMProjectile = reach.teleportShot(controller);
		// A teleport follows the enemies, so it is worked out every frame.
		if (shot != null) {
			moveTo = teleportSpot(shot, heading);
			tapTo = null;
			reach.legKey = null;
		} else if (changed) {
			tapTo = reach.tapDestination(controller, heading);
			moveTo = reach.destination(controller, heading, charge);
		}
		spot.visible = prefs.dot && (moveTo != null || tapTo != null);
		if (!spot.visible)
			return;
		spot.x = center.x;
		spot.y = center.y;
		placeDot(mainDot, moveTo);
		placeDot(tapDot, tapTo);
	}

	function placeDot(dot:Shape, to:Array<Float>):Void {
		dot.visible = to != null;
		if (to == null)
			return;
		dot.x = to[0];
		dot.y = to[1];
	}

	/**
	 * The shot homes on the enemy that best matches your aim, scored here as the game does, and you
	 * arrive where it hits. With no enemy in range there is no teleport.
	 */
	function teleportSpot(shot:GMProjectile, heading:Float):Array<Float> {
		var center = hero.worldCenter;
		var radians:Float = heading * Math.PI / 180;
		var range:Float = shot.Range;
		var byDistance:Float = shot.HomingDistWeight;
		var byAim:Float = shot.HomingAngleWeight;
		var size:Float = shot.CollisionSize;
		var team:Int = hero.team;
		var best:Float = -99999;
		var found:Array<Float> = null;
		for (foe in foes) {
			var entry:Foe = foe;
			var npc:NPCGameObject = entry.npc;
			if (npc.isDestroyed || npc.isDead() || !npc.isAttackable || npc.team == team)
				continue;
			var at = npc.worldCenter;
			var x:Float = at.x - center.x;
			var y:Float = at.y - center.y;
			var away:Float = Math.sqrt(x * x + y * y);
			if (away <= 0 || away > range)
				continue;
			var score:Float = 20 / away * byDistance + (x * Math.cos(radians) + y * Math.sin(radians)) / away * byAim;
			if (score <= best)
				continue;
			best = score;
			// The shot stops on the enemy's edge.
			var bodies = npc.navCollisions;
			var edge:Float = bodies != null && bodies.length > 0 ? Body.radius(bodies[0]) : 0;
			var kept:Float = Math.max(0, away - edge - size) / away;
			found = [x * kept, y * kept];
		}
		return found;
	}

	/** The chosen length on screen, turned into world units with the camera's zoom. */
	function laneLength():Float {
		if (!prefs.enemy || !prefs.lanes)
			return 0;
		var from:Point = world.localToGlobal(new Point(0, 0));
		var to:Point = world.localToGlobal(new Point(100, 0));
		var zoom:Float = Math.abs(to.x - from.x) / 100;
		// Some screens report a size that cannot be right.
		var dpi:Float = Math.max(72, Math.min(240, Capabilities.screenDPI));
		return zoom > 0 ? prefs.laneLength / 2.54 * dpi / zoom : 0;
	}

	/**
	 * A lane ahead of every enemy shot in flight, on the ground where the game tests its hit, which is
	 * under the drawn arrow. Ends where the shot would: at its range or at a wall.
	 */
	function updateShots(team:Int):Void {
		flying = [];
		var g = lanes.graphics;
		g.clear();
		var floor = hero.distributedDungeonFloor;
		if (floor == null || laneUnits <= 0)
			return;
		var list:Dynamic = @:privateAccess floor.mProjectiles;
		if (list == null)
			return;
		for (item in Dictionaries.keys(list)) {
			var shot:ProjectileGameObject = cast item;
			if (shot.isDestroyed)
				continue;
			var side:Int = shot.team;
			if (side == team || side == (DBGlobal.TEAM_ENVIRONMENT : Int) || side == (DBGlobal.TEAM_3 : Int))
				continue;
			if (shot.gmAttack.Team == "FRIENDLY")
				continue;
			// Standard enemies only. The shooter may be gone already.
			var owner:Foe = foes.get(Std.string(@:privateAccess shot.mParentActorId));
			if (owner != null && owner.big)
				continue;
			var speed = shot.velocity;
			var pace:Float = Math.sqrt(speed.x * speed.x + speed.y * speed.y);
			var view = @:privateAccess shot.mProjectileView;
			if (pace <= 0 || view == null)
				continue;
			// The drawn position moves smoothly between game ticks; the offset takes it back to the ground.
			var offset = @:privateAccess shot.mVisualOffset;
			var at = shot.position;
			// A shot fired this very tick has not been drawn yet: its picture is still at (0, 0).
			var drawn:Bool = view.root.x != 0 || view.root.y != 0;
			var x:Float = (drawn ? view.root.x : at.x) - offset.x;
			var y:Float = (drawn ? view.root.y : at.y) - offset.y;
			var dirX:Float = speed.x / pace;
			var dirY:Float = speed.y / pace;
			var length:Float = laneUnits;
			var start = @:privateAccess shot.mStartPosition;
			var gone:Float = Math.sqrt((at.x - start.x) * (at.x - start.x) + (at.y - start.y) * (at.y - start.y));
			var range:Float = @:privateAccess shot.mRange;
			if (@:privateAccess shot.mUseRange)
				length = Math.min(length, range - gone);
			if (length > 0 && !shot.gmProjectile.IgnoreWalls)
				length *= walls.open(hero, x, y, x + dirX * length, y + dirY * length);
			if (length <= 0)
				continue;
			var half:Float = shot.gmProjectile.CollisionSize * @:privateAccess shot.mCollisionScale;
			var acrossX:Float = -dirY * half;
			var acrossY:Float = dirX * half;
			var endX:Float = x + dirX * length;
			var endY:Float = y + dirY * length;
			// A shot in flight is an attack under way.
			g.beginFill(prefs.dangerColor);
			g.moveTo(x + acrossX, y + acrossY);
			g.lineTo(endX + acrossX, endY + acrossY);
			g.lineTo(endX - acrossX, endY - acrossY);
			g.lineTo(x - acrossX, y - acrossY);
			g.endFill();
			flying.push(new Shape2(Shape2.BOX, (x + endX) / 2, (y + endY) / 2, length / 2, half, 0, Math.atan2(dirY, dirX)));
		}
	}

	/** Whether holding this weapon leads to a charged attack. */
	function chargedAttack(controller:WeaponController):Bool {
		if (!Std.isOfType(controller, ScalingWeaponController))
			return false;
		var scaling:ScalingWeaponController = cast controller;
		return @:privateAccess scaling.mChargeReleaseGMAttack != null;
	}

	function updateFoe(foe:Foe, team:Int, heroX:Float, heroY:Float):Void {
		var npc:NPCGameObject = foe.npc;
		var side:Int = npc.team;
		var bombing:Bool = foe.bomb && prefs.bombs;
		// Not the heroes' side, not scenery, not the traps that hurt everyone. Bombs count whoever's they are,
		// unless they are the heroes'.
		var hostile:Bool = !npc.isDestroyed && !npc.isDead() && side != team
			&& (bombing || (side != (DBGlobal.TEAM_ENVIRONMENT : Int) && side != (DBGlobal.TEAM_3 : Int)));
		if (!hostile) {
			foe.hide();
			layer(foe, heroX, heroY);
			foe.body.art.visible = false;
			return;
		}
		foe.watch(reach, laneUnits);
		layer(foe, heroX, heroY);
		foe.danger.visible = bombing || (prefs.enemy && (prefs.idle || !foe.resting));
		foe.gas.visible = foe.danger.visible;
		// A bomb's hitbox shows in the danger color, even though you cannot hit it.
		if (bombing) {
			foe.body.show(npc, prefs.dangerColor);
			return;
		}
		if (!npc.isAttackable) {
			foe.body.art.visible = false;
			return;
		}
		var inReach:Bool = prefs.targets && foe.body.touchedBy(npc, shapes, heroX, heroY);
		if (inReach && walled)
			inReach = walls.clear(hero, heroX, heroY, npc.worldCenter.x, npc.worldCenter.y);
		// With enemy hitboxes off, a target you can reach still shows.
		if (!prefs.hitFoes && !inReach) {
			foe.body.art.visible = false;
			return;
		}
		foe.body.show(npc, inReach ? prefs.dangerColor : prefs.foeColor);
	}

	/** Puts an enemy's area on screen or takes it off, idle areas below attacks. */
	function layer(foe:Foe, heroX:Float, heroY:Float):Void {
		var near:Bool = foe.shapes.length > 0 && Math.abs(foe.x - heroX) < NEAR_X && Math.abs(foe.y - heroY) < NEAR_Y;
		var level:Int = !near ? -1 : (foe.resting ? 0 : 1);
		if (level == foe.layered)
			return;
		unlayer(foe);
		if (level == 0) {
			idleAreas.addChild(foe.danger);
			idleGas.addChild(foe.gas);
		} else if (level == 1) {
			attacks.addChild(foe.gas);
			attacks.addChild(foe.danger);
		}
		foe.layered = level;
	}

	function unlayer(foe:Foe):Void {
		if (foe.danger.parent != null)
			foe.danger.parent.removeChild(foe.danger);
		if (foe.gas.parent != null)
			foe.gas.parent.removeChild(foe.gas);
		foe.layered = -1;
	}

	function updateAlly(ally:Ally):Void {
		var actor:HeroGameObject = ally.actor;
		if (actor.isDestroyed || actor.isDead()) {
			ally.body.art.visible = false;
			return;
		}
		var mine:Bool = actor == hero;
		var color:Int = mine ? prefs.youColor : prefs.allyColor;
		// Shown even with this kind of hitbox off, when there is something to say.
		var marked:Bool = false;
		if (mine ? prefs.warnings : prefs.allyWarnings) {
			for (foe in foes) {
				var entry:Foe = foe;
				// Only attacks under way: an enemy's idle area is no warning.
				if (!entry.resting && entry.shapes.length > 0 && ally.body.touchedBy(actor, entry.shapes, entry.x, entry.y)) {
					marked = true;
					break;
				}
			}
			if (prefs.enemy && ally.body.touchedBy(actor, flying, 0, 0))
				marked = true;
			if (marked)
				color = prefs.dangerColor;
		}
		// Comes before a danger warning: only the buff's own shapes count.
		if (!mine && scrollShown && prefs.scrollAllies) {
			var from = hero.worldCenter;
			var to = actor.worldCenter;
			if (ally.body.touchedBy(actor, shapes, from.x, from.y, true) && (!walled || walls.clear(hero, from.x, from.y, to.x, to.y))) {
				color = Prefs.SCROLL_COLOR;
				marked = true;
			}
		}
		if (!(mine ? prefs.hitSelf : prefs.hitAllies) && !marked) {
			ally.body.art.visible = false;
			return;
		}
		ally.body.show(actor, color);
	}
}
