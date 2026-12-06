# WorkManager / Room (AdMob 이 끌고 옴): Room 은 생성된 *_Impl 클래스를 리플렉션(no-arg 생성자)으로 만든다.
# R8 full mode 가 생성자를 지우면 앱 시작 시 WorkManager 초기화가 실패하므로 남겨 둔다(하루살이에서 겪음).
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }

# flutter_local_notifications: 예약 알림을 Gson 으로 저장했다가 재부팅·예약 시각에 다시 읽는다.
# 난독화로 필드 이름이 바뀌면 예약 알림이 안 울린다.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
