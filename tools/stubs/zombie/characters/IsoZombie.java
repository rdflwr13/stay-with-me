package zombie.characters;

import zombie.iso.IsoMovingObject;
import zombie.iso.Vector2;

public class IsoZombie extends IsoGameCharacter {
    public boolean ghost;
    public boolean crawling;
    public boolean inactive;
    public float timeSinceSeenFlesh = 100000.0f;
    public IsoMovingObject spottedLast;
    public int lastTargetSeenX = -1;
    public int lastTargetSeenY = -1;
    public int lastTargetSeenZ = -1;
    public float allowRepathDelay;
    public final Vector2 vectorToTarget = new Vector2();

    public boolean isFakeDead() {
        return false;
    }

    public IsoMovingObject getTarget() {
        return null;
    }

    public void setTarget(IsoMovingObject t) {
    }

    public float getTargetSeenTime() {
        return 0f;
    }

    public void setTargetSeenTime(float seconds) {
    }

    public void spotted(IsoMovingObject other, boolean bForced) {
    }

    public boolean isTargetVisible() {
        return false;
    }

    public boolean isNoTeeth() {
        return false;
    }

    public boolean isRemoteZombie() {
        return false;
    }

    public boolean isUseless() {
        return false;
    }

    public void setUseless(boolean useless) {
    }

    public boolean isReanimatedForGrappleOnly() {
        return false;
    }

    public void setStaggerBack(boolean bStaggerBack) {
    }

    public void setPlayerAttackPosition(String playerAttackPosition) {
    }

    public short getOnlineID() {
        return 0;
    }

    public String getBiteSoundName() {
        return "";
    }
}
