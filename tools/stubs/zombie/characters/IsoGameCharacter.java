package zombie.characters;

import zombie.ai.StateMachine;
import zombie.ai.astar.AStarPathFinderResult;
import zombie.characterTextures.BloodBodyPartType;
import zombie.characters.BodyDamage.BodyDamage;
import zombie.core.skinnedmodel.advancedanimation.IAnimationVariableSlot;
import zombie.core.skinnedmodel.visual.ItemVisuals;
import zombie.inventory.InventoryItem;
import zombie.iso.IsoMovingObject;
import zombie.iso.Vector2;
import zombie.pathfind.Path;
import zombie.pathfind.PathFindBehavior2;
import zombie.scripting.objects.CharacterTrait;

public class IsoGameCharacter extends IsoMovingObject {
    private boolean updateModelTextures;

    public void checkUpdateModelTextures() {
    }

    public BodyDamage getBodyDamage() {
        return null;
    }

    public void getItemVisuals(ItemVisuals itemVisuals) {
    }

    public boolean addHole(BloodBodyPartType part) {
        return false;
    }

    public boolean addHole(BloodBodyPartType part, boolean allLayers) {
        return false;
    }

    public void addBlood(BloodBodyPartType part, boolean scratched, boolean bitten, boolean allLayers) {
    }

    public void splatBloodFloorBig() {
    }

    public void pathToCharacter(IsoGameCharacter target) {
    }

    public void pathToLocationF(float x, float y, float z) {
    }

    public StateMachine getStateMachine() {
        return null;
    }

    public AStarPathFinderResult getFinder() {
        return null;
    }

    public PathFindBehavior2 getPathFindBehavior2() {
        return null;
    }

    public void setPath2(Path path) {
    }

    public boolean isDead() {
        return false;
    }

    public void setHitReaction(String hitReaction) {
    }

    public boolean hasHitReaction() {
        return false;
    }

    public String getHitReaction() {
        return null;
    }

    public IAnimationVariableSlot setVariable(String key, String value) {
        return null;
    }

    public IAnimationVariableSlot setVariable(String key, boolean value) {
        return null;
    }

    public boolean getVariableBoolean(String key) {
        return false;
    }

    public String getVariableString(String key) {
        return "";
    }

    public void clearVariable(String key) {
    }

    public String getActionStateName() {
        return null;
    }

    public void setZombiesDontAttack(boolean b) {
    }

    public boolean isZombiesDontAttack() {
        return false;
    }

    public Stats getStats() {
        return null;
    }

    public Vector2 getLookVector(Vector2 v) {
        return v;
    }

    public String testDotSide(IsoMovingObject target) {
        return "";
    }

    public int getSurroundingAttackingZombies() {
        return 0;
    }

    public int getSurroundingAttackingZombies(boolean includeCrawlers) {
        return 0;
    }

    public boolean hasTrait(CharacterTrait characterTrait) {
        return false;
    }

    public boolean isGodMod() {
        return false;
    }

    public boolean isSitOnGround() {
        return false;
    }

    public boolean isFallOnFront() {
        return false;
    }

    public float getBodyPartClothingDefense(Integer part, boolean bite, boolean bullet) {
        return 0.0F;
    }

    public void setAttackedBy(IsoGameCharacter attackedBy) {
    }

    public InventoryItem getPrimaryHandItem() {
        return null;
    }

    public void setFallOnFront(boolean fallOnFront) {
    }

    public void setHitFromBehind(boolean hitFromBehind) {
    }

    public void setKnockedDown(boolean knockedDown) {
    }

    public static class TorchInfo {
        public int id;
        public float x;
        public float y;
        public float z;
        public float r;
        public float g;
        public float b;
        public float angleX;
        public float angleY;
        public float dist;
        public float strength;
        public boolean cone;
        public float dot;
        public int focusing;

        public static TorchInfo alloc() {
            return new TorchInfo();
        }

        public static void release(TorchInfo info) {
        }
    }
}
