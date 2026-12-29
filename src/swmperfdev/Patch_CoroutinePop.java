package swmperfdev;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className = "se.krka.kahlua.vm.Coroutine", methodName = "popCallFrame", isAdvice = true)
public final class Patch_CoroutinePop {
    private Patch_CoroutinePop() {
    }

    @Patch.OnEnter
    public static void enter() {
        SwmPerfProf.onPop();
    }
}
