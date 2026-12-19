package fmod;

public class javafmod {
    public static long FMOD_System_CreateSound(String name_or_data, long mode) {
        return 0L;
    }

    public static long FMOD_System_PlaySound(long sound, boolean paused) {
        return 0L;
    }

    public static int FMOD_Sound_Release(long sound) {
        return 0;
    }

    public static long FMOD_Sound_GetLength(long sound, long timeunit) {
        return 0L;
    }

    public static int FMOD_Channel_Stop(long channel) {
        return 0;
    }

    public static int FMOD_Channel_SetPaused(long channel, boolean paused) {
        return 0;
    }

    public static int FMOD_Channel_SetVolume(long channel, float volume) {
        return 0;
    }

    public static boolean FMOD_Channel_IsPlaying(long channel) {
        return false;
    }

    public static int FMOD_Channel_Set3DAttributes(long channel, float x, float y, float z, float vx, float vy, float vz) {
        return 0;
    }

    public static int FMOD_Channel_Set3DMinMaxDistance(long channel, float mindistance, float maxdistance) {
        return 0;
    }

    public static int FMOD_Channel_Set3DOcclusion(long channel, float directocclusion, float reverbocclusion) {
        return 0;
    }

    public static int FMOD_Channel_SetPriority(long channel, int priority) {
        return 0;
    }

    public static int FMOD_Channel_SetChannelGroup(long channel, long channelgroup) {
        return 0;
    }
}
