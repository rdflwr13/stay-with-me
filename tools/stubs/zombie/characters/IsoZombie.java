package zombie.characters;

import zombie.iso.IsoMovingObject;

public class IsoZombie extends IsoGameCharacter {
    public boolean ghost;

    public boolean isFakeDead() {
        return false;
    }

    public IsoMovingObject getTarget() {
        return null;
    }
}
