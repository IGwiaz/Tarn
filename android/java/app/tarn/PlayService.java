package app.tarn;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.ServiceInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.os.IBinder;
import android.os.PowerManager;

/** Keeps the sound going with the screen off, and puts play and pause on the lock screen. */
public class PlayService extends Service {
    static volatile boolean running;
    private static PlayService me;
    private MediaSession session;
    private AudioManager audio;
    private AudioFocusRequest focus;
    private PowerManager.WakeLock wake;
    private Bitmap art;
    private boolean on, holding, resumeLater, listening;
    private String title = "Tarn", sub = "";

    private final BroadcastReceiver unplugged = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { MainActivity.command("pause()"); }
    };

    @Override public void onCreate() {
        super.onCreate();
        me = this; running = true;
        getSystemService(NotificationManager.class).createNotificationChannel(new NotificationChannel("play", "Playing", NotificationManager.IMPORTANCE_LOW));
        audio = getSystemService(AudioManager.class);
        wake = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "tarn:play");
        wake.setReferenceCounted(false);
        focus = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            .setWillPauseWhenDucked(false).setOnAudioFocusChangeListener(f -> {
                if (f == AudioManager.AUDIOFOCUS_LOSS) { resumeLater = false; holding = false; MainActivity.command("pause()"); }
                else if (f == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) { resumeLater = on; MainActivity.command("pause()"); }
                else if (f == AudioManager.AUDIOFOCUS_GAIN && resumeLater) { resumeLater = false; MainActivity.command("play()"); }
            }).build();
        art = Bitmap.createBitmap(512, 512, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(art);
        c.drawColor(Color.parseColor("#07353E"));
        Drawable d = getDrawable(R.drawable.bowl);
        d.setBounds(-120, -120, 632, 632); d.draw(c);
        session = new MediaSession(this, "Tarn");
        session.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { MainActivity.command("play()"); }
            @Override public void onPause() { MainActivity.command("pause()"); }
            @Override public void onStop() { close(); }
        });
        session.setSessionActivity(openApp());
        session.setActive(true);
    }

    private PendingIntent openApp() { return PendingIntent.getActivity(this, 1, new Intent(this, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE); }
    private PendingIntent act(String a, int n) { return PendingIntent.getService(this, n, new Intent(this, PlayService.class).setAction(a), PendingIntent.FLAG_IMMUTABLE); }

    @Override public int onStartCommand(Intent i, int flags, int id) {
        String a = i == null ? "" : String.valueOf(i.getAction());
        if (a.equals("toggle")) MainActivity.command("toggle()");
        else if (a.equals("close")) { show(); close(); return START_NOT_STICKY; }
        else if (a.equals("state")) { on = i.getBooleanExtra("on", false); title = i.getStringExtra("title"); sub = i.getStringExtra("sub"); }
        show();
        return START_NOT_STICKY;
    }

    static void direct(boolean on, String title, String sub) { PlayService s = me; if (s != null) { s.on = on; s.title = title; s.sub = sub; s.show(); } }

    private void show() {
        session.setMetadata(new MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE, title).putString(MediaMetadata.METADATA_KEY_ARTIST, sub).putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, art).build());
        session.setPlaybackState(new PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE | PlaybackState.ACTION_PLAY_PAUSE | PlaybackState.ACTION_STOP)
            .setState(on ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED, PlaybackState.PLAYBACK_POSITION_UNKNOWN, on ? 1f : 0f).build());
        Notification n = new Notification.Builder(this, "play").setSmallIcon(R.drawable.ic_status).setLargeIcon(art).setContentTitle(title).setContentText(sub).setContentIntent(openApp())
            .setVisibility(Notification.VISIBILITY_PUBLIC).setOngoing(on).setShowWhen(false).setDeleteIntent(act("close", 3))
            .addAction(new Notification.Action.Builder(Icon.createWithResource(this, on ? R.drawable.ic_pause : R.drawable.ic_play), on ? "Pause" : "Play", act("toggle", 2)).build())
            .addAction(new Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_close), "Close", act("close", 3)).build())
            .setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken()).setShowActionsInCompactView(0, 1)).build();
        startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK);
        if (on) {
            wake.acquire(12 * 60 * 60 * 1000L);
            if (!holding) holding = audio.requestAudioFocus(focus) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
            if (!listening) { registerReceiver(unplugged, new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)); listening = true; }
        } else quietDown();
    }

    private void quietDown() {
        if (wake.isHeld()) wake.release();
        if (listening) { unregisterReceiver(unplugged); listening = false; }
        if (holding && !resumeLater) { audio.abandonAudioFocusRequest(focus); holding = false; }
    }

    private void close() { resumeLater = false; MainActivity.command("pause()"); stopForeground(STOP_FOREGROUND_REMOVE); stopSelf(); }
    @Override public void onTaskRemoved(Intent i) { close(); }
    @Override public void onDestroy() { running = false; me = null; resumeLater = false; quietDown(); session.release(); super.onDestroy(); }
    @Override public IBinder onBind(Intent i) { return null; }
}
