package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.network.fields.hit.Player;

@Patch(className = "zombie.network.fields.hit.Player", methodName = "process", isAdvice = true)
public final class Patch_HitPlayerProcess {
    public static volatile boolean bound;

    private Patch_HitPlayerProcess() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This Player self) {
        if (self == null) {
            return false;
        }
        IsoGameCharacter character = self.getCharacter();
        if (!(character instanceof IsoZombie)) {
            return false;
        }
        character.setHitReaction("BiteDefended");
        character.setVariable("PlayerHitReaction", "");
        character.setVariable("ZombieHitReaction", "Chainsaw");
        character.setCloseKilled(false);
        character.setHitFromBehind(false);
        character.setFallOnFront(false);
        character.setKnockedDown(false);
        character.setOnFloor(false);
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.fields.hit.Player.process (companion target)");
        }
        return true;
    }
}
