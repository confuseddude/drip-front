# Release builds strip code that nothing appears to call. These are created by
# name at run time, so R8 can't see that they're needed.

# WorkManager (gallery uploads) opens its Room database by reflection at
# start-up: without its constructor the app dies before the first frame.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.ListenableWorker { <init>(android.content.Context, androidx.work.WorkerParameters); }

# flutter_local_notifications stores scheduled notices as JSON through Gson.
-keep class com.dexterous.** { *; }
-keepattributes Signature

# ML Kit (Selfie Coordinator) finds its detectors by class name.
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.mlkit.** { *; }
