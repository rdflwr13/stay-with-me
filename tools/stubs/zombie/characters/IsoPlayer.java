package zombie.characters;

import java.util.Stack;

import zombie.iso.IsoMovingObject;

public class IsoPlayer extends IsoGameCharacter {
    public boolean CanSee(IsoMovingObject other) {
        return false;
    }

    public int getPlayerNum() {
        return 0;
    }

    public boolean isAnimal() {
        return false;
    }

    public void updateLOS() {
    }

    public Stack<IsoMovingObject> getSpottedList() {
        return null;
    }

    public Stack<IsoMovingObject> getLastSpotted() {
        return null;
    }
}
