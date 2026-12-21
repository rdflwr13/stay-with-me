package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;

@Patch(className = "zombie.ai.states.AttackState", methodName = "execute", isAdvice = true, strictMatch = true)
public final class Patch_AttackExecute {
    public static volatile boolean bound;

    private Patch_AttackExecute() {
    }

    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) IsoGameCharacter owner) {
        if (!(owner instanceof IsoZombie)) {
            return;
        }
        IsoZombie z = (IsoZombie) owner;
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion == null || z.getTarget() != companion) {
            return;
        }
        z.setVariable("AttackType", "bite");
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.ai.states.AttackState.execute");
        }
    }
}
