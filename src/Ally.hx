package mods.reach_vision;

import distributedObjects.HeroGameObject;

/** A player's hero, yours or another's, and its hitbox. */
class Ally {
	public var actor:HeroGameObject;
	public var body:Body = new Body();

	public function new(actor:HeroGameObject) {
		this.actor = actor;
	}
}
