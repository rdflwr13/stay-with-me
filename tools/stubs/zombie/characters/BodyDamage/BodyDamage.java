package zombie.characters.BodyDamage;

import java.util.ArrayList;

import zombie.characters.IsoGameCharacter;

public final class BodyDamage {
    public BodyDamage(IsoGameCharacter parentCharacter) {
    }

    public BodyPart getBodyPart(BodyPartType type) {
        return null;
    }

    public ArrayList<BodyPart> getBodyParts() {
        return null;
    }

    public IsoGameCharacter getParentChar() {
        return null;
    }

    public float getOverallBodyHealth() {
        return 100.0F;
    }

    public void setOverallBodyHealth(float overallBodyHealth) {
    }

    public void calculateOverallHealth() {
    }

    public void ReduceGeneralHealth(float val) {
    }

    public void RestoreToFullHealth() {
    }

    public void SetScratched(int bodyPartIndex, boolean scratched) {
    }

    public void SetCut(int bodyPartIndex, boolean cut) {
    }

    public void SetBitten(int bodyPartIndex, boolean bitten) {
    }

    public boolean IsInfected(int bodyPartIndex) {
        return false;
    }

    public boolean IsFakeInfected(int bodyPartIndex) {
        return false;
    }

    public void DisableFakeInfection(int bodyPartIndex) {
    }

    public boolean isInfected() {
        return false;
    }

    public void setInfected(boolean infected) {
    }

    public boolean isIsFakeInfected() {
        return false;
    }

    public void setIsFakeInfected(boolean isFakeInfected) {
    }

    public float getInfectionTime() {
        return -1.0F;
    }

    public void setInfectionTime(float worldHours) {
    }

    public float getInfectionMortalityDuration() {
        return -1.0F;
    }

    public void setInfectionMortalityDuration(float worldHours) {
    }

    public boolean isReduceFakeInfection() {
        return false;
    }

    public void setReduceFakeInfection(boolean reduceFakeInfection) {
    }

    public void Update() {
    }
}
