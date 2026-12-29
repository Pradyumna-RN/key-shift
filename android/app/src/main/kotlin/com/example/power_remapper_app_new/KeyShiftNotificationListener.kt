package com.example.power_remapper_app_new

import android.service.notification.NotificationListenerService

/**
 * Minimal notification listener (does not read notification content).
 *
 * Declaring it lets the user grant "Notification access" on OEM skins such as
 * Vivo/OriginOS where Do Not Disturb policy access is only unlocked after
 * notification listener access is enabled.
 */
class KeyShiftNotificationListener : NotificationListenerService()
