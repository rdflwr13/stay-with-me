package zombie;

import zombie.characters.BodyDamage.BodyPart;
import zombie.characters.IsoGameCharacter;

public class CombatManager {
    private static final CombatManager INSTANCE = new CombatManager();

    public static CombatManager getInstance() {
        return INSTANCE;
    }

    public void applyDamage(IsoGameCharacter isoGameCharacter, float damageAmount) {
    }

    public void applyDamage(BodyPart bodyPart, float damageAmount) {
    }
}
