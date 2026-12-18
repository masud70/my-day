# Shrinker rules for the release build.

# device_calendar turns its models into JSON with Gson, by field name.
-keep class com.builttoroam.devicecalendar.models.** { *; }
-keepattributes Signature, *Annotation*

# Flutter's deferred components are not used; silence the missing Play Core classes.
-dontwarn com.google.android.play.core.**
