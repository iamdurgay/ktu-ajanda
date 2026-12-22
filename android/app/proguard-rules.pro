# flutter_local_notifications (Gson TypeToken koruma kuralları)
# Android R8/ProGuard küçültmesinin ScheduledNotification listesindeki
# generic tip bilgisini silmesini ("Missing type parameter") önler.
-keepattributes Signature, InnerClasses, EnclosingMethod
-keepattributes RuntimeVisibleAnnotations, AnnotationDefault

-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken { *; }
-keep class com.google.gson.annotations.** { *; }

-keep class com.dexterous.** { *; }
-dontwarn com.dexterous.**
