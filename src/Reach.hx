package mods.hitboxes_and_reach;

import actor.ActorGameObject;
import combat.weapon.ChargeWeaponController;
import combat.weapon.ScalingWeaponController;
import combat.weapon.WeaponController;
import combat.weapon.WeaponGameObject;
import distributedObjects.HeroGameObjectOwner;
import distributedObjects.NPCGameObject;
import facade.DBFacade;
import gameMasterDictionary.GMAttack;
import gameMasterDictionary.GMModifier;
import gameMasterDictionary.GMProjectile;
import gameMasterDictionary.GMWeaponItem;

/**
 * Works out where a weapon's attack would hit and where it would take the hero, from the same data
 * and the same formulas as the game's `ScalingWeaponController` and attack timeline actions.
 */
class Reach {
	/** The game's data calls these magic, but they are hits up close: the Frost Trolls' attacks. */
	static final UP_CLOSE = ["EN_TROLL_DRILL", "EN_TROLL_SMASH"];
	/** The attack of the Jungle, Cave and Devil Brutes. */
	static inline final FART = "EN_FART_ATTACK";

	/** How long before a shot leaves its lane takes the danger color: 5 frames at 24 a second, about 0.2 s. */
	public static inline final SHOT_WARNING = 5;

	/** The color of what is only waiting, set by Main. */
	public var waitColor:Int = 0xFFD83D;

	var facade:DBFacade;
	var actor:ActorGameObject;
	var out:Array<Shape2>;
	var heading:Float = 0;
	var scale:Float = 1;
	/** The attacker's own size, which also pushes its hits further ahead. */
	var size:Float = 1;
	/** Whether a hit made through a spawned actor is followed: the hammers'. */
	var spawns:Bool = false;
	/** Leaves out shots and magic: set for enemies, not for your own weapon. */
	var closeOnly:Bool = false;
	/** Whether `yOffset` puts a hit to the side of the aim: the Meteor Orb's charged attack. */
	var sideways:Bool = false;

	/** Values of a scaling weapon at the charge asked for. */
	var shots:Int = 1;
	var spread:Float = 0;
	var shotRange:Float = 0;
	var dashLength:Float = 0;
	var dashTime:Float = 0;

	/** Distances your dashes have really covered, by attack and nominal distance. */
	public var learned:Map<String, Float> = new Map();

	/** The single dash behind the last `destination`, to recognise and measure it; null if none. */
	public var legKey:String;
	public var legSpeed:Float = 0;
	public var legLeast:Float = 0;
	public var legMost:Float = 0;

	var legs:Int = 0;

	/** The attacks each kind of enemy uses, by its constant; built on first use. */
	var attackLists:Map<String, Map<String, Bool>>;

	public function new(facade:DBFacade) {
		this.facade = facade;
	}

	/** `charge` goes from 0 to 1 while the button is held, and is negative when it is not. */
	public function read(hero:HeroGameObjectOwner, controller:WeaponController, heading:Float, charge:Float):Array<Shape2> {
		this.actor = hero;
		this.heading = heading;
		closeOnly = false;
		sideways = false;
		size = hero.actorData.scale;
		out = [];
		var weapon:WeaponGameObject = controller.weapon;
		var data:GMWeaponItem = weapon.weaponData;
		scale = weapon.collisionScale();
		var type:String = data.MasterType;
		// The Nova Staff's blast is followed too, should it come from a spawned actor.
		spawns = type == "HAMMER_TYPE" || isNovaStaff(data);
		shots = 1;
		spread = 0;
		shotRange = 0;
		dashLength = 0;
		dashTime = 0;
		var trap:Bool = isTrap(data);
		// A trap's throw grows with the charge: nothing to show until it has some.
		if (trap ? charge <= 0 : !hasReach(weapon, data))
			return out;
		if (scales(controller))
			fullCharge(weapon, data, trap ? charge : 1);
		var constant:String = data.Constant;
		if (constant == "HERO_FLAME_METEOR_ORB") {
			// The normal attack first, so that the charged one is drawn over it.
			var attacks:Array<Dynamic> = data.AttackArray;
			addAttack(attacks[0], true);
			for (shape in out)
				shape.tap = true;
			// Its meteors fall ahead, behind, left and right.
			sideways = true;
		}
		addAttack(mainAttack(data), true);
		// A hit that lasts is listed at its start and at its end: once is enough.
		out = unique(out);
		// A charm has two circles, its hit and the wider one of its buff: only the smaller is shown.
		if (type == "DRAGON_CHARM_TYPE")
			out = smallest(out);
		// The rune's pulse starts small and ends large: only how far it ends is shown.
		if (constant == "HERO_FLAME_PULSE_RUNE")
			out = largest(out);
		// The Nova Staff's blast around the hero: always one circle, never more.
		if (isNovaStaff(data))
			out = oneCircle(out);
		return out;
	}

	/** Nova Staffs only, the legendary Polaris included: the Arc and Blast Staffs are left out. */
	static function isNovaStaff(data:GMWeaponItem):Bool {
		var kind:String = (data.MasterType + " " + data.Constant).toUpperCase();
		var names:String = (data.Constant + " " + data.ChargeAttack).toUpperCase();
		return kind.indexOf("STAFF") >= 0 && names.indexOf("NOVA") >= 0;
	}

	/** The widest circle; if the blast has none (shots flying out), one around the hero as far as they go. */
	static function oneCircle(list:Array<Shape2>):Array<Shape2> {
		var found:Shape2 = null;
		var far:Float = 0;
		for (shape in list) {
			var piece:Shape2 = shape;
			far = Math.max(far, piece.extent());
			if (piece.kind == Shape2.CIRCLE && (found == null || piece.r > found.r))
				found = piece;
		}
		if (found != null)
			return [found];
		return far > 0 ? [new Shape2(Shape2.CIRCLE, 0, 0, 0, 0, far)] : [];
	}

	static function largest(list:Array<Shape2>):Array<Shape2> {
		var found:Shape2 = null;
		for (shape in list) {
			if (found == null || shape.r > found.r)
				found = shape;
		}
		return found == null ? list : [found];
	}

	static function smallest(list:Array<Shape2>):Array<Shape2> {
		var found:Shape2 = null;
		for (shape in list) {
			if (found == null || shape.r < found.r)
				found = shape;
		}
		return found == null ? list : [found];
	}

	public static function isTrap(data:GMWeaponItem):Bool {
		var type:String = data.MasterType;
		return type == "TRAP_TYPE";
	}

	/** The weapons whose reach is shown, traps aside. */
	static function hasReach(weapon:WeaponGameObject, data:GMWeaponItem):Bool {
		var type:String = data.MasterType;
		// Every hammer: Heavy Hammer, Heavier Hammer, War Mallet and Battle Hammer.
		if (type == "SCROLL_TYPE" || type == "DRAGON_CHARM_TYPE" || type == "HAMMER_TYPE")
			return true;
		if (isNovaStaff(data))
			return true;
		var constant:String = data.Constant;
		// Muramasa is the legendary Regular Katana.
		if (constant == "HERO_REGULAR_KATANA")
			return weapon.legendaryModifier != null;
		return constant == "HERO_FLAME_PULSE_RUNE" || constant == "HERO_FLAME_METEOR_ORB";
	}

	/** A charge weapon is a subclass of a scaling one, but releases without any scaling. */
	static function scales(controller:WeaponController):Bool {
		return Std.isOfType(controller, ScalingWeaponController) && !Std.isOfType(controller, ChargeWeaponController);
	}

	/** The charged attack, or the tap attack of a weapon that has none (hammers, scrolls, charms). */
	static function mainAttack(data:GMWeaponItem):String {
		var charged:String = data.ChargeAttack;
		if (charged != null && charged != "")
			return charged;
		var attacks:Array<Dynamic> = data.AttackArray;
		return attacks != null && attacks.length > 0 ? attacks[0] : null;
	}

	function find(constant:String):GMAttack {
		if (constant == null || constant == "")
			return null;
		return cast facade.gameMaster.attackByConstant.itemFor(constant);
	}

	/** The projectile of an attack that teleports the hero to what it hits, or null. */
	public function teleportShot(controller:WeaponController):GMProjectile {
		var attack:GMAttack = find(mainAttack(controller.weapon.weaponData));
		if (attack == null || !attack.SetTeleport)
			return null;
		return cast facade.gameMaster.projectileByConstant.itemFor(attack.Projectile);
	}

	/**
	 * Where the attack's own movement takes the hero, from where it stands: [x, y], or null when it
	 * barely moves. An attack that comes back, as Flame Dive does, gives its far end.
	 */
	public function destination(controller:WeaponController, heading:Float, charge:Float):Array<Float> {
		var data:GMWeaponItem = controller.weapon.weaponData;
		var distance:Float = 0;
		var duration:Float = 0;
		if (scales(controller)) {
			var min:Float = number(data.ScalingHeroMinDistance);
			distance = min + (number(data.ScalingHeroMaxDistance) - min) * (charge < 0 ? 1 : charge);
			duration = number(data.ScalingDistanceTime);
		}
		var at:Array<Float> = [0.0, 0.0];
		var far:Array<Float> = [0.0, 0.0];
		legs = 0;
		legKey = null;
		move(mainAttack(data), heading, distance, duration, at, far, 0);
		// There and back again cannot be measured from where you end up.
		if (legs != 1)
			legKey = null;
		// Less than the hero's own width: a step, not a change of place.
		return far[0] * far[0] + far[1] * far[1] < 45 * 45 ? null : far;
	}

	/**
	 * Where the tap attack takes the hero, for the Long Sword alone: the only weapon whose tap goes
	 * the opposite way to its charged attack. Null for the others. Call before `destination`,
	 * which sets `legKey`.
	 */
	public function tapDestination(controller:WeaponController, heading:Float):Array<Float> {
		var attacks:Array<Dynamic> = controller.weapon.weaponData.AttackArray;
		if (attacks == null || attacks.length == 0)
			return null;
		var tap:String = attacks[0];
		if (tap != "IMPALE_DASH_BACK")
			return null;
		var at:Array<Float> = [0.0, 0.0];
		var far:Array<Float> = [0.0, 0.0];
		move(tap, heading, 0, 0, at, far, 0);
		return far[0] * far[0] + far[1] * far[1] < 45 * 45 ? null : far;
	}

	function move(constant:String, heading:Float, scaled:Float, time:Float, at:Array<Float>, far:Array<Float>, depth:Int):Void {
		var attack:GMAttack = find(constant);
		if (attack == null || depth > 3)
			return;
		var timeline:Dynamic = facade.timelineFactory.getTimelineJson(attack.AttackTimeline);
		if (timeline == null || timeline.frames == null)
			return;
		var frames:Array<Dynamic> = timeline.frames;
		var queued:Array<String> = [];
		for (frame in frames) {
			var actions:Array<Dynamic> = frame.actions;
			if (actions == null)
				continue;
			for (action in actions) {
				var type:String = action.type;
				if (type == "queueAttack") {
					queued.push(action.attackName);
				} else if (type == "attackautomove") {
					var distance:Float = scaled > 0 ? scaled : number(attack.MoveAmount);
					var duration:Float = time > 0 ? time : number(attack.MoveDuration);
					if (distance <= 0 || duration <= 0)
						continue;
					var radians:Float = (number(attack.MoveAngle) + heading) * Math.PI / 180;
					var key:String = constant + ":" + Math.round(distance);
					var length:Float = setLength(constant);
					// A set length is not measured over: `legs` stays at 0, so there is no `legKey`.
					if (length <= 0) {
						var estimate:Float = covered(distance, duration);
						legs++;
						legKey = key;
						legSpeed = distance / duration;
						legLeast = estimate * 0.5;
						legMost = distance * 1.15;
						var known:Null<Float> = learned.get(key);
						length = known != null ? known : estimate;
					}
					at[0] += Math.cos(radians) * length;
					at[1] += Math.sin(radians) * length;
					if (at[0] * at[0] + at[1] * at[1] > far[0] * far[0] + far[1] * far[1] + 1) {
						far[0] = at[0];
						far[1] = at[1];
					}
				}
			}
		}
		// Queued attacks play once this one is over.
		for (next in queued)
			move(next, heading, scaled, time, at, far, depth + 1);
	}

	/**
	 * Dashes so short in time that the game moves you for more steps than their duration says: it only
	 * stops them on the first step after it, and the speed holds for that step too. 100 units a step.
	 * 0 for the others, which are estimated. Change a number here to move the green dot.
	 */
	static function setLength(constant:String):Float {
		if (constant == "KATANA_SHADOW_SLASH") // Light Katana, Kusanagi
			return 300;
		if (constant == "IMPALE_DASH_FORWARD" || constant == "IMPALE_DASH_BACK") // Long Sword, charged and tap
			return 350;
		return 0;
	}

	/**
	 * Where an enemy's close-range attack in progress hits. No dash is added: the shapes follow the
	 * enemy as the server moves it.
	 */
	public function readEnemy(enemy:ActorGameObject, attack:GMAttack, frames:Array<Dynamic>, heading:Float, frame:Int,
			shotLength:Float, dropSpent:Bool):Array<Shape2> {
		actor = enemy;
		this.heading = heading;
		sideways = false;
		spawns = false;
		size = enemy.actorData.scale;
		out = [];
		// A buff, as a tiger's howl, cannot hurt you.
		if (friendlyAttack(attack))
			return out;
		var weapon:WeaponGameObject = enemy.currentWeapon;
		scale = weapon != null ? weapon.collisionScale() : 1;
		// Shots and magic only when a length is asked for: standard enemies, with shot lanes on.
		var ranged:Bool = rangedOrMagic(attack);
		if (ranged && shotLength <= 0)
			return out;
		for (step in frames) {
			var actions:Array<Dynamic> = step.actions;
			if (actions == null)
				continue;
			var at:Float = number(step.frame);
			for (action in actions) {
				var type:String = action.type;
				if (type == "circleCollider" || type == "rectangleCollider") {
					// With `dropSpent`, an area that has already hit is left out.
					if (!dropSpent || at + number(action.lifeTime) + SHOT_WARNING >= frame)
						addHit(action, 0, 0);
				}
				// A shot not fired yet: once it is, its lane follows the shot itself.
				else if (type == "projectile" && shotLength > 0 && at > frame)
					addLane(action, attack, shotLength, at - frame > SHOT_WARNING);
			}
		}
		if (attack != null && attack.Constant == FART)
			markFart(0);
		return out;
	}

	/**
	 * The fart attack hits twice: a circle around the Brute, which stays in the enemy color, then the
	 * long cloud ahead of it, which gets the fart's color.
	 */
	function markFart(first:Int):Void {
		for (i in first...out.length)
			out[i].fart = out[i].kind != Shape2.CIRCLE;
	}

	/** The first stretch of a shot an enemy is about to fire: a rectangle as wide as its hitbox. */
	function addLane(action:Dynamic, attack:GMAttack, length:Float, early:Bool):Void {
		var projectile:GMProjectile = cast facade.gameMaster.projectileByConstant.itemFor(attack.Projectile);
		if (projectile == null)
			return;
		var size:Float = number(projectile.CollisionSize) * scale;
		var base:Float = number(action.headingOffsetAngle);
		var radians:Float = (heading + base) * Math.PI / 180;
		var ahead:Float = number(action.headingOffset);
		var x:Float = Math.cos(radians) * ahead + number(action.xOffset) * scale;
		var y:Float = Math.sin(radians) * ahead + number(action.yOffset) * scale;
		// A shot with a random aim: the middle and both edges of where it can go.
		var random:Float = number(action.headingRandomnessAngle);
		for (jitter in (random > 0 ? [-random, 0.0, random] : [0.0])) {
			var direction:Float = (heading + base + jitter) * Math.PI / 180;
			out.push(new Shape2(Shape2.BOX, x + Math.cos(direction) * length / 2, y + Math.sin(direction) * length / 2,
				length / 2, size, 0, direction));
			if (early) {
				var lane:Shape2 = out[out.length - 1];
				lane.tint = waitColor;
				lane.waits = true;
				lane.calm = true;
			}
		}
	}

	/**
	 * Everything an enemy that is not attacking could hit up close: every melee attack it uses,
	 * its lunge included.
	 */
	public function readIdle(enemy:NPCGameObject, heading:Float):Array<Shape2> {
		actor = enemy;
		this.heading = heading;
		out = [];
		closeOnly = true;
		sideways = false;
		spawns = false;
		size = enemy.actorData.scale;
		dashLength = 0;
		dashTime = 0;
		var own:Map<String, Bool> = ownAttacks(enemy);
		var weapons = enemy.weapons;
		if (weapons == null)
			return out;
		for (i in 0...weapons.length) {
			var weapon:WeaponGameObject = weapons[i];
			if (weapon == null)
				continue;
			scale = weapon.collisionScale();
			var data:GMWeaponItem = weapon.weaponData;
			var attacks:Array<Dynamic> = data.AttackArray;
			if (attacks != null) {
				for (constant in attacks) {
					if (own == null || own.exists(constant)) {
						var first:Int = out.length;
						addAttack(constant, true);
						if (constant == FART)
							markFart(first);
					}
				}
			}
			if (own == null || own.exists(data.ChargeAttack))
				addAttack(data.ChargeAttack, true);
		}
		return unique(out);
	}

	/** The blast of a bomb or a mine, around it. The data calls some of them magic: all of it counts. */
	public function readBomb(bomb:NPCGameObject):Array<Shape2> {
		actor = bomb;
		heading = 0;
		closeOnly = false;
		sideways = false;
		spawns = false;
		size = bomb.actorData.scale;
		shots = 1;
		spread = 0;
		shotRange = 0;
		dashLength = 0;
		dashTime = 0;
		var weapon:WeaponGameObject = bomb.currentWeapon;
		scale = weapon != null ? weapon.collisionScale() : 1;
		out = [];
		var own:Map<String, Bool> = ownAttacks(bomb);
		if (own != null) {
			for (constant in own.keys())
				addAttack(constant, true);
		}
		return unique(out);
	}

	/**
	 * Where a floor trap hits: the areas and shots of its own attacks, the shots no longer than
	 * `length`. A trap with no such data gets its own footprint, one shape across its middle.
	 */
	public function readTrap(trap:NPCGameObject, heading:Float, length:Float, explosive:Bool = false):Array<Shape2> {
		actor = trap;
		this.heading = heading;
		closeOnly = false;
		sideways = false;
		// A barrel's blast may come from an actor it spawns.
		spawns = explosive;
		size = trap.actorData.scale;
		shots = 1;
		spread = 0;
		shotRange = 0;
		dashLength = 0;
		dashTime = 0;
		var weapon:WeaponGameObject = trap.currentWeapon;
		scale = weapon != null ? weapon.collisionScale() : 1;
		out = [];
		var own:Map<String, Bool> = ownAttacks(trap);
		if (own != null) {
			for (constant in own.keys())
				addAttack(constant, true);
		}
		// A barrel has no attack of its own: its blast is listed apart, as what it does when it dies.
		if (explosive && trap.gmNpc != null) {
			var data:Dynamic = row("Npc", trap.gmNpc.Constant);
			if (data != null) {
				var death:String = data.DeathAttack;
				addAttack(death, true);
			}
		}
		for (shape in out) {
			var piece:Shape2 = shape;
			if (piece.kind != Shape2.PATH || length <= 0)
				continue;
			var dx:Float = piece.w - piece.x;
			var dy:Float = piece.h - piece.y;
			var long:Float = Math.sqrt(dx * dx + dy * dy);
			if (long > length) {
				piece.w = piece.x + dx * length / long;
				piece.h = piece.y + dy * length / long;
			}
		}
		if (explosive) {
			// Around the barrel itself, whatever offset the data gives: the middle of its own hitbox.
			var bodies = trap.navCollisions;
			var origin = trap.worldCenter;
			var x:Float = bodies != null && bodies.length > 0 ? bodies[0].worldCenter.x - origin.x : 0;
			var y:Float = bodies != null && bodies.length > 0 ? bodies[0].worldCenter.y - origin.y : 0;
			for (shape in out) {
				var piece:Shape2 = shape;
				if (piece.kind != Shape2.PATH) {
					piece.x = x;
					piece.y = y;
				}
			}
			return unique(out);
		}
		var found:Array<Shape2> = out.length > 0 ? unique(out) : footprint(trap);
		center(trap, found);
		return found;
	}

	/** The two posts furthest apart, as [x, y, x, y] from the trap's centre; null for a trap without two. */
	public static function posts(trap:NPCGameObject):Array<Float> {
		var bodies = trap.navCollisions;
		if (bodies == null || bodies.length < 2)
			return null;
		var origin = trap.worldCenter;
		var best:Float = 0;
		var ends:Array<Float> = null;
		for (i in 0...bodies.length) {
			for (j in i + 1...bodies.length) {
				var a = bodies[i].worldCenter;
				var b = bodies[j].worldCenter;
				var apart:Float = (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y);
				var least:Float = Body.radius(bodies[i]) * 3;
				if (apart > best && apart > least * least) {
					best = apart;
					ends = [a.x - origin.x, a.y - origin.y, b.x - origin.x, b.y - origin.y];
				}
			}
		}
		return ends;
	}

	/** A gate's area is slid along the line of its posts until it sits halfway between them. */
	static function center(trap:NPCGameObject, list:Array<Shape2>):Void {
		var ends:Array<Float> = posts(trap);
		if (ends == null || list.length == 0)
			return;
		var x:Float = 0;
		var y:Float = 0;
		for (shape in list) {
			var piece:Shape2 = shape;
			// Shots go where they go.
			if (piece.kind == Shape2.PATH)
				return;
			x += piece.x / list.length;
			y += piece.y / list.length;
		}
		var dx:Float = ends[2] - ends[0];
		var dy:Float = ends[3] - ends[1];
		var shift:Float = (((ends[0] + ends[2]) / 2 - x) * dx + ((ends[1] + ends[3]) / 2 - y) * dy) / (dx * dx + dy * dy);
		for (shape in list) {
			var piece:Shape2 = shape;
			piece.x = piece.x + dx * shift;
			piece.y = piece.y + dy * shift;
		}
	}

	/** Between the two ends of a trap made of two posts, or the circle of a trap made of one. */
	static function footprint(trap:NPCGameObject):Array<Shape2> {
		var bodies = trap.navCollisions;
		if (bodies == null || bodies.length == 0)
			return [];
		var origin = trap.worldCenter;
		var first = bodies[0].worldCenter;
		var last = bodies[bodies.length - 1].worldCenter;
		var radius:Float = Body.radius(bodies[0]);
		var dx:Float = last.x - first.x;
		var dy:Float = last.y - first.y;
		var apart:Float = Math.sqrt(dx * dx + dy * dy);
		var x:Float = (first.x + last.x) / 2 - origin.x;
		var y:Float = (first.y + last.y) / 2 - origin.y;
		if (apart <= radius * 2)
			return [new Shape2(Shape2.CIRCLE, x, y, 0, 0, radius)];
		// Only the way between the posts, not the posts themselves.
		return [new Shape2(Shape2.BOX, x, y, apart / 2 - radius, radius, 0, Math.atan2(dy, dx))];
	}

	/**
	 * Enemies share weapons that list more attacks than each of them uses: a Brute's club also holds
	 * the long-range attack of the stronger Brutes. The enemy's own list is in the game's data,
	 * `Attack1` and on, which the game does not copy to its `GMNpc`. Null when it has none.
	 */
	function ownAttacks(enemy:NPCGameObject):Map<String, Bool> {
		return enemy.gmNpc == null ? null : attacksOf(enemy.gmNpc.Constant);
	}

	function attacksOf(npc:String):Map<String, Bool> {
		if (attackLists == null) {
			attackLists = new Map();
			var json:Dynamic = facade.gameMasterJson;
			var rows:Array<Dynamic> = json.Npc;
			for (row in rows) {
				var list:Map<String, Bool> = new Map();
				var any:Bool = false;
				for (i in 1...11) {
					var name:Dynamic = Reflect.field(row, "Attack" + i);
					if (name != null && name != "") {
						list.set(Std.string(name), true);
						any = true;
					}
				}
				if (any)
					attackLists.set(Std.string(row.Constant), list);
			}
		}
		return attackLists.get(npc);
	}

	/** A row of the game's data by its constant, for the debug log; null when there is none. */
	public function row(table:String, constant:String):Dynamic {
		var rows:Array<Dynamic> = Reflect.field(facade.gameMasterJson, table);
		if (rows != null) {
			for (entry in rows) {
				if (entry.Constant == constant)
					return entry;
			}
		}
		return null;
	}

	static function friendlyAttack(attack:GMAttack):Bool {
		if (attack == null)
			return false;
		var team:String = attack.Team;
		return team == "FRIENDLY";
	}

	/** Attacks often share a hit: drawn twice, it would look stronger than the rest. */
	static function unique(list:Array<Shape2>):Array<Shape2> {
		var seen:Map<String, Bool> = new Map();
		var kept:Array<Shape2> = [];
		for (shape in list) {
			var piece:Shape2 = shape;
			var key:String = piece.kind + ":" + Math.round(piece.x) + ":" + Math.round(piece.y) + ":" + Math.round(piece.w) + ":"
				+ Math.round(piece.h) + ":" + Math.round(piece.r) + ":" + Math.round(piece.angle * 100) + ":" + piece.fart;
			if (seen.exists(key))
				continue;
			seen.set(key, true);
			kept.push(piece);
		}
		return kept;
	}

	/**
	 * The game moves you in 24 physics steps a second, never more than 100 units in one: a fast dash
	 * ends well short of the distance in its data.
	 */
	static function covered(distance:Float, duration:Float):Float {
		var steps:Int = Std.int(Math.max(1, Math.floor(duration * 24 + 0.001)));
		return Math.min(distance / duration / 24, 100) * steps;
	}

	function fullCharge(weapon:WeaponGameObject, data:GMWeaponItem, charge:Float):Void {
		var min:Float = number(data.ScalingMinProjectiles);
		var max:Float = number(data.ScalingMaxProjectiles);
		if (min > 1 || max > 1)
			shots = Math.ceil(min + (max - min) * charge);
		var start:Float = number(data.ScalingProjectileStartAngle);
		var angle:Float = shots > 1 ? start + (number(data.ScalingProjectileEndAngle) - start) * charge : 0;
		var extra:Int = 0;
		var modifiers = weapon.modifierList;
		if (modifiers != null) {
			for (i in 0...modifiers.length) {
				var modifier:GMModifier = modifiers[i];
				var more:Float = number(modifier.MAX_PROJECTILES);
				if (more > 0)
					shots += Std.int(more * charge);
				var wider:Float = number(modifier.INCREASED_PROJECTILE_ANGLE_PERCENT);
				if (wider >= 0)
					extra += Std.int(wider * angle * more);
			}
		}
		if (shots < 1)
			shots = 1;
		spread = Std.int((angle + extra) / shots);
		var near:Float = number(data.ScalingProjectileMinDistance);
		shotRange = near + (number(data.ScalingProjectileMaxDistance) - near) * charge;
		var short:Float = number(data.ScalingHeroMinDistance);
		dashLength = short + (number(data.ScalingHeroMaxDistance) - short) * charge;
		dashTime = number(data.ScalingDistanceTime);
	}

	function addAttack(constant:String, followQueued:Bool):Void {
		if (constant == null || constant == "")
			return;
		var attack:GMAttack = cast facade.gameMaster.attackByConstant.itemFor(constant);
		if (attack == null || (closeOnly && (rangedOrMagic(attack) || friendlyAttack(attack))))
			return;
		var timeline:Dynamic = facade.timelineFactory.getTimelineJson(attack.AttackTimeline);
		if (timeline == null || timeline.frames == null)
			return;
		var frames:Array<Dynamic> = timeline.frames;
		var team:String = attack.Team;
		var friendly:Bool = team == "FRIENDLY";

		// The dash, if the attack has one: hits that come after it start further along.
		var dashStart:Float = -1;
		var distance:Float = dashLength > 0 ? dashLength : number(attack.MoveAmount);
		var duration:Float = dashTime > 0 ? dashTime : number(attack.MoveDuration);
		var dashAngle:Float = (number(attack.MoveAngle) + heading) * Math.PI / 180;

		for (frame in frames) {
			var actions:Array<Dynamic> = frame.actions;
			if (actions == null)
				continue;
			var at:Float = number(frame.frame);
			for (action in actions) {
				var type:String = action.type;
				if (type == "attackautomove") {
					dashStart = at;
				} else if (type == "circleCollider" || type == "rectangleCollider") {
					// A hit that lasts moves with the hero: show where it starts and where it ends.
					var life:Float = number(action.lifeTime);
					var ends:Array<Float> = life > 1 ? [at, at + life] : [at];
					for (moment in ends) {
						var moved:Float = dashed(moment, dashStart, distance, duration);
						addHit(action, Math.cos(dashAngle) * moved, Math.sin(dashAngle) * moved);
						out[out.length - 1].friendly = friendly;
					}
				} else if (type == "projectile" && !closeOnly) {
					var moved:Float = dashed(at, dashStart, distance, duration);
					addShots(action, attack, Math.cos(dashAngle) * moved, Math.sin(dashAngle) * moved);
				} else if (type == "spawnNpcForAttack" && spawns) {
					var moved:Float = dashed(at, dashStart, distance, duration);
					addSpawn(action, Math.cos(dashAngle) * moved, Math.sin(dashAngle) * moved);
				} else if (type == "queueAttack" && followQueued) {
					addAttack(action.attackName, false);
				}
			}
		}
	}

	/**
	 * War Mallet and Battle Hammer do not hit by themselves: their swing spawns a fissure just ahead,
	 * and the fissure's own attack is what hits. It has its own size, not your weapon's.
	 */
	function addSpawn(action:Dynamic, movedX:Float, movedY:Float):Void {
		var own:Map<String, Bool> = attacksOf(action.spawnname);
		if (own == null)
			return;
		var radians:Float = heading * Math.PI / 180;
		var ahead:Float = number(action.offset);
		var x:Float = movedX + Math.cos(radians) * ahead;
		var y:Float = movedY + Math.sin(radians) * ahead;
		var weaponScale:Float = scale;
		var heroSize:Float = size;
		scale = 1;
		size = 1;
		spawns = false;
		var first:Int = out.length;
		for (constant in own.keys())
			addAttack(constant, false);
		for (i in first...out.length) {
			// Through a typed local: the game's script compiler cannot add to a field of `out[i]`.
			var piece:Shape2 = out[i];
			piece.x = piece.x + x;
			piece.y = piece.y + y;
		}
		scale = weaponScale;
		size = heroSize;
		spawns = true;
	}

	/** As the game's data labels the attack. */
	static function rangedOrMagic(attack:GMAttack):Bool {
		if (attack == null || UP_CLOSE.indexOf(attack.Constant) >= 0)
			return false;
		var type:String = attack.AttackType;
		return type == "SHOOTING" || type == "MAGIC";
	}

	function dashed(frame:Float, start:Float, distance:Float, duration:Float):Float {
		if (start < 0 || distance <= 0 || duration <= 0)
			return 0;
		return distance * Math.max(0, Math.min(1, (frame - start) / 24 / duration));
	}

	function addHit(action:Dynamic, movedX:Float, movedY:Float):Void {
		var radians:Float = heading * Math.PI / 180;
		// As the game does: only `xOffset` turns with the heading.
		var forward:Float = number(action.xOffset) * scale * size;
		var x:Float = movedX + Math.cos(radians) * forward + number(action.xGlobalOffset) * scale;
		var y:Float = movedY + Math.sin(radians) * forward + number(action.yGlobalOffset) * scale;
		if (sideways) {
			var side:Float = number(action.yOffset) * scale * size;
			x -= Math.sin(radians) * side;
			y += Math.cos(radians) * side;
		}
		if (action.type == "circleCollider") {
			out.push(new Shape2(Shape2.CIRCLE, x, y, 0, 0, number(action.radius) * scale));
			return;
		}
		var turn:Float = heading % 360;
		if (turn < 0)
			turn += 360;
		var tilt:Float = number(action.rotation);
		turn += turn > 90 && turn < 270 ? -tilt : tilt;
		out.push(new Shape2(Shape2.BOX, x, y, number(action.halfWidth) * scale, number(action.halfHeight) * scale, 0, turn * Math.PI / 180));
	}

	function addShots(action:Dynamic, attack:GMAttack, movedX:Float, movedY:Float):Void {
		var projectile:GMProjectile = cast facade.gameMaster.projectileByConstant.itemFor(attack.Projectile);
		if (projectile == null)
			return;
		var size:Float = number(projectile.CollisionSize) * scale;
		var range:Float = shotRange > 0 ? shotRange : number(projectile.Range);
		var pattern:String = projectile.FlightPattern;
		if (pattern == "ORBITER") {
			out.push(new Shape2(Shape2.CIRCLE, movedX, movedY, 0, 0, range + size));
			return;
		}
		if (pattern == "BOOMERANG") {
			range *= 0.5; // an estimate: it steers back on its own
		} else {
			var lasts:Float = number(projectile.ProjSpeedF) * number(projectile.Lifetime) / 1000;
			if (lasts > 0)
				range = Math.min(range, lasts);
		}
		var base:Float = number(action.headingOffsetAngle);
		var radians:Float = (heading + base) * Math.PI / 180;
		var ahead:Float = number(action.headingOffset);
		var x:Float = movedX + Math.cos(radians) * ahead + number(action.xOffset) * scale;
		var y:Float = movedY + Math.sin(radians) * ahead + number(action.yOffset) * scale;
		var random:Float = number(action.headingRandomnessAngle);
		for (i in 0...shots) {
			var side:Float = i % 2 == 0 ? 1 : -1;
			var angle:Float = (base + spread * Std.int((i + 1) / 2)) * side;
			for (jitter in (random > 0 ? [-random, 0.0, random] : [0.0])) {
				var direction:Float = (heading + angle + jitter) * Math.PI / 180;
				out.push(new Shape2(Shape2.PATH, x, y, x + Math.cos(direction) * range, y + Math.sin(direction) * range, size));
			}
		}
	}

	/** A number from the game's data, where it may be missing or written as text. */
	static function number(value:Dynamic):Float {
		if (value == null)
			return 0;
		var read:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(read) ? 0 : read;
	}
}
