package zombie.characters.BodyDamage;

import zombie.characters.IsoGameCharacter;

public final class BodyPart {
    public BodyPart(BodyPartType partType, IsoGameCharacter parent) {
    }

    public BodyPartType getType() {
        return null;
    }

    public int getIndex() {
        return 0;
    }

    public IsoGameCharacter getParentChar() {
        return null;
    }

    public float getHealth() {
        return 100.0F;
    }

    public boolean HasInjury() {
        return false;
    }

    public boolean bleeding() {
        return false;
    }

    public boolean scratched() {
        return false;
    }

    public boolean isCut() {
        return false;
    }

    public boolean isDeepWounded() {
        return false;
    }

    public boolean bitten() {
        return false;
    }

    public boolean haveGlass() {
        return false;
    }

    public boolean haveBullet() {
        return false;
    }

    public boolean bandaged() {
        return false;
    }

    public boolean isBandageDirty() {
        return false;
    }

    public boolean stitched() {
        return false;
    }

    public boolean isInfectedWound() {
        return false;
    }

    public void setInfectedWound(boolean infectedWound) {
    }

    public boolean IsInfected() {
        return false;
    }

    public void SetInfected(boolean inf) {
    }

    public boolean IsFakeInfected() {
        return false;
    }

    public void SetFakeInfected(boolean inf) {
    }

    public void DisableFakeInfection() {
    }

    public float getScratchTime() {
        return 0.0F;
    }

    public float getCutTime() {
        return 0.0F;
    }

    public float getBiteTime() {
        return 0.0F;
    }

    public float getDeepWoundTime() {
        return 0.0F;
    }

    public float getBleedingTime() {
        return 0.0F;
    }

    public float getBandageLife() {
        return 0.0F;
    }

    public float getStitchTime() {
        return 0.0F;
    }

    public float getAlcoholLevel() {
        return 0.0F;
    }

    public float getFractureTime() {
        return 0.0F;
    }

    public float getSplintFactor() {
        return 0.0F;
    }

    public float getBurnTime() {
        return 0.0F;
    }

    public boolean isNeedBurnWash() {
        return false;
    }

    public float getWoundInfectionLevel() {
        return 0.0F;
    }

    public String getBandageType() {
        return null;
    }

    public void DamageUpdate() {
    }

    public void generateDeepWound() {
    }

    public void generateDeepShardWound() {
    }

    public void setHaveGlass(boolean haveGlass) {
    }

    public void setHaveBullet(boolean haveBullet, int doctorLevel) {
    }

    public void setDeepWounded(boolean wounded) {
    }

    public void setStitched(boolean stitched) {
    }

    public void setStitchTime(float stitchTime) {
    }

    public void setBleeding(boolean bleeding) {
    }

    public void setBleedingTime(float bleedingTime) {
    }

    public void setAlcoholLevel(float alcoholLevel) {
    }

    public void setBandaged(boolean bandaged, float bandageLife) {
    }

    public void setScratched(boolean scratched, boolean forceNoInfection) {
    }

    public void setCut(boolean cut, boolean forceNoInfection) {
    }

    public void SetBitten(boolean bitten) {
    }
}
