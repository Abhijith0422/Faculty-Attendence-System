const functions = require("firebase-functions/v2");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const admin = require("firebase-admin");

admin.initializeApp();

const db = admin.firestore();
const messaging = admin.messaging();

/**
 * Helper: send FCM notification to a user by their UID
 */
async function sendToUser(uid, title, body) {
  try {
    const userDoc = await db.collection("users").doc(uid).get();
    if (!userDoc.exists) return;

    const fcmToken = userDoc.data().fcmToken;
    if (!fcmToken) {
      console.log(`No FCM token for user ${uid}`);
      return;
    }

    await messaging.send({
      token: fcmToken,
      notification: { title, body },
      android: {
        priority: "high",
        notification: {
          sound: "default",
          channelId: "fas_channel_v2",
        },
      },
    });

    console.log(`Notification sent to ${uid}: ${title}`);
  } catch (err) {
    console.error(`Failed to send notification to ${uid}:`, err.message);
  }
}

/**
 * Parse a time string like "9:00 AM", "10:30 PM", "14:30" into
 * { hour, minute } in 24-hour format.
 */
function parseClassTime(timeStr) {
  try {
    let str = timeStr.trim().toUpperCase();
    // If range like "9:00 AM - 10:00 AM", take start
    str = str.split("-")[0].trim();

    let hour, minute;
    if (str.includes("AM") || str.includes("PM")) {
      const isPM = str.includes("PM");
      const cleaned = str.replace("AM", "").replace("PM", "").trim();
      const parts = cleaned.split(":");
      hour = parseInt(parts[0], 10);
      minute = parts.length > 1 ? parseInt(parts[1], 10) : 0;
      if (isPM && hour !== 12) hour += 12;
      if (!isPM && hour === 12) hour = 0;
    } else {
      const parts = str.split(":");
      hour = parseInt(parts[0], 10);
      minute = parts.length > 1 ? parseInt(parts[1], 10) : 0;
    }

    if (isNaN(hour) || isNaN(minute)) return null;
    return { hour, minute };
  } catch (_) {
    return null;
  }
}

/**
 * Scheduled Cloud Function — runs every minute in IST.
 *
 * Reads all timetables, checks which classes start in ~5 minutes
 * (warning) or right now (on-time), and sends FCM to those faculty.
 *
 * Window: ±30 seconds around the target time so a slightly off-schedule
 * invocation still fires exactly once per class per alert type.
 *
 * NOTE: Requires Firebase Blaze (pay-as-you-go) plan.
 */
exports.sendTimetableAlerts = onSchedule(
  { schedule: "every 1 minutes", timeZone: "Asia/Kolkata" },
  async (_event) => {
    // Current IST time
    const nowUtc = new Date();
    const istOffsetMs = 5.5 * 60 * 60 * 1000; // UTC+5:30
    const nowIst = new Date(nowUtc.getTime() + istOffsetMs);

    const currentHour = nowIst.getUTCHours();
    const currentMin = nowIst.getUTCMinutes();
    const currentTotalMin = currentHour * 60 + currentMin;

    const days = [
      "Sunday", "Monday", "Tuesday", "Wednesday",
      "Thursday", "Friday", "Saturday",
    ];
    const todayName = days[nowIst.getUTCDay()];

    console.log(
      `[TimetableAlerts] ${todayName} ${currentHour}:${String(currentMin).padStart(2, "0")} IST`
    );

    // Fetch all timetable documents
    const snapshot = await db.collection("timetables").get();
    if (snapshot.empty) {
      console.log("[TimetableAlerts] No timetables found.");
      return;
    }

    const promises = [];

    for (const doc of snapshot.docs) {
      const data = doc.data();
      const facultyId = data.facultyId;
      if (!facultyId) continue;

      const schedule = data.schedule || {};
      const todayClasses = schedule[todayName] || [];
      if (todayClasses.length === 0) continue;

      for (const cls of todayClasses) {
        const subject = cls.subject || "Class";
        const room = cls.room ? ` — Room ${cls.room}` : "";
        const parsed = parseClassTime(cls.time || "");
        if (!parsed) continue;

        const classTotalMin = parsed.hour * 60 + parsed.minute;
        const diffMin = classTotalMin - currentTotalMin;

        // 5-minute warning: fire when current time is 5 min before class (±0.5 min window)
        if (diffMin >= 4.5 && diffMin < 5.5) {
          console.log(`[TimetableAlerts] 5-min warning → ${facultyId} for ${subject}`);
          promises.push(
            sendToUser(
              facultyId,
              "⏰ Class in 5 minutes",
              `${subject}${room}`
            )
          );
        }

        // On-time alert: fire when current time matches class start (±0.5 min window)
        if (diffMin >= -0.5 && diffMin < 0.5) {
          console.log(`[TimetableAlerts] On-time alert → ${facultyId} for ${subject}`);
          promises.push(
            sendToUser(
              facultyId,
              "🔔 Class Starting Now",
              `${subject}${room}`
            )
          );
        }
      }
    }

    await Promise.all(promises);
    console.log(`[TimetableAlerts] Done. Sent ${promises.length} notification(s).`);
  }
);

/**
 * Trigger: fires when a leave document is updated.
 * Handles:
 *   1. Leave status change (pending → approved/rejected) → notify the leave owner
 *   2. substituteStatus change (pending → accepted/rejected) → notify the leave owner
 */
exports.onLeaveUpdated = functions.firestore.onDocumentUpdated(
  "leaves/{leaveId}",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();

    const userId = after.userId;
    const leaveType = after.leaveType || "Leave";

    // 1. Leave admin approval/rejection
    if (before.status !== after.status && after.status !== "pending") {
      const approved = after.status === "approved";
      await sendToUser(
        userId,
        approved ? "✅ Leave Approved" : "❌ Leave Rejected",
        `Your ${leaveType} leave request has been ${after.status}.`
      );
    }

    // 2. Substitute accepted/rejected the request → notify requester
    if (
      before.substituteStatus !== after.substituteStatus &&
      after.substituteStatus !== "pending" &&
      after.substituteStatus !== "not-required"
    ) {
      const subName = after.substituteName || "Your substitute";
      const accepted = after.substituteStatus === "accepted";
      await sendToUser(
        userId,
        accepted ? "✅ Substitution Accepted" : "❌ Substitution Rejected",
        `${subName} has ${after.substituteStatus} your substitution request.`
      );
    }

    return null;
  }
);
