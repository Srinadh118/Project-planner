# Smart attendance system admin

> A attendance management application for a school administrators.

- Status: **active**
- Progress: **88%** (66/75 tasks)

## v1 · active

**Target:** Dec 23 (2 days late)

**Progress:** 66/75 tasks · 88%

- [ ] Students · Add student form that follows the server: the school's custom fields, student limit, required admission number, RFID and surname, and date of birth as dd/mm/yyyy. (needs device / test-server check)
- [ ] Students · Clearing a field on edit is supported by the server. Check the app offers it. (not built / needs API)
- [ ] Student attendance · Day-by-day student calendar API with holidays (backend future update). (not built / needs API)
- [ ] Messages to parents · Messages sent from the app should show on the website. This needs a backend check. (needs device / test-server check)
- [ ] Messages to parents · SMS or WhatsApp delivery (it is app notification only for now). (not built / needs API)
- [ ] Not built yet (new or changed APIs needed) · Live bus tracking on a map. (not built / needs API)
- [ ] Not built yet (new or changed APIs needed) · Leave requests: approve or reject. (not built / needs API)
- [ ] Not built yet (new or changed APIs needed) · Fee dues, view only. (not built / needs API)
- [ ] Not built yet (new or changed APIs needed) · Birthdays today and this month (parked, not for this update). (not built / needs API)
- [x] Staff · Mark staff In, Out or Late (no API for it yet, so this is blocked on the backend). (not built / needs API) _(done Dec 22)_
- [x] Staff · The server must confirm it accepts the Active/Inactive change (needs the test server). (needs device / test-server check) _(done Dec 22)_
- [x] Student attendance · Faster attendance list (paging and "changed only") is not on the test server yet. (needs device / test-server check) _(done Dec 22)_
- [x] Home tab · Update notices pushed to the server from test builds only, off on live. (needs device / test-server check) _(done Dec 22)_
- [x] Sign in and security · Move saved login data to secure storage. (not built / needs API) _(done Dec 22)_
- [x] Sign in and security · Session expiry: refresh once, then go back to login. (needs device / test-server check) _(done Dec 22)_
- [x] Sign in and security · Login with user name and password. _(done Dec 22)_
- [x] Sign in and security · Token refresh and logout. _(done Dec 22)_
- [x] Sign in and security · Messages for wrong password, too many attempts (15-minute wait) and server unreachable. _(done Dec 22)_
- [x] Sign in and security · Login goes straight to the server with no "No internet" pre-check (my earlier fix, not yet tested on a device). _(done Dec 22)_
- [x] Sign in and security · Role selector for Admin, Driver and Staff. _(done Dec 22)_
- [x] Sign in and security · 3-slide welcome tour and a school splash screen. _(done Dec 22)_
- [x] Sign in and security · Optional 4-digit mPIN or phone unlock. 5 wrong PINs, or "Forgot mPIN", sign you out. _(done Dec 22)_
- [x] Home tab · Greeting, date, school logo, name, school ID and academic year. _(done Dec 22)_
- [x] Home tab · Today's student attendance summary for the school and each class. _(done Dec 22)_
- [x] Home tab · Today's staff summary. _(done Dec 22)_
- [x] Home tab · Warning card when an attendance device has not connected for a set time. _(done Dec 22)_
- [x] Home tab · Banners for pending uploads and failed uploads. _(done Dec 22)_
- [x] Home tab · Quick actions that can be switched on or off in Settings. _(done Dec 22)_
- [x] Home tab · Quick tour card. _(done Dec 22)_
- [x] Home tab · Counts of classes, sections and sessions. _(done Dec 22)_
- [x] Home tab · School details (phone, email, address), with a retry if they fail to load. _(done Dec 22)_
- [x] Home tab · What's New button with unread count and a download link for the latest app. _(done Dec 22)_
- [x] Home tab · Settings (dark mode, quick actions) and Logout with confirmation. _(done Dec 22)_
- [x] Students · Search students by name or class, with filters and sorting. _(done Dec 22)_
- [x] Students · Student list by session, class and section. Classes are ordered by name (Nursery, LKG, UKG, then 1st, 2nd and so on). _(done Dec 22)_
- [x] Students · View student details. _(done Dec 22)_
- [x] Students · Edit student details and photo. _(done Dec 22)_
- [x] Students · Add student: face-guided camera or gallery, crop, form, preview, submit. _(done Dec 22)_
- [x] Students · Add student saves on the phone first and uploads in the background. _(done Dec 22)_
- [x] Students · Pending and failed uploads screen to retry or delete. _(done Dec 22)_
- [x] Students · "Missing details" filter (no photo, mobile, card ID or date of birth) and "photo missing first" sort. _(done Dec 22)_
- [x] Students · Call or WhatsApp a parent from details, list, search and attendance. _(done Dec 22)_
- [x] Student attendance · Pick date, session, class and section. _(done Dec 22)_
- [x] Student attendance · Tick In, Out and Late. _(done Dec 22)_
- [x] Student attendance · Status filter (all, present, late, absent) and search. _(done Dec 22)_
- [x] Student attendance · Mark all In, Late or Out. Students already marked are left alone. _(done Dec 22)_
- [x] Student attendance · In and Late stay open after session time, on days that allow it. Out follows session timing. _(done Dec 22)_
- [x] Student attendance · Change In to Late after In was marked. _(done Dec 22)_
- [x] Student attendance · Confirm summary before saving, with a "parents will be messaged" warning for today. _(done Dec 22)_
- [x] Student attendance · "Show inactive" switch. _(done Dec 22)_
- [x] Student attendance · Send absent alerts to parents. _(done Dec 22)_
- [x] Student attendance · Pull down to refresh. _(done Dec 22)_
- [x] Student attendance · Monthly attendance by class, with a low-attendance filter (below 75% or a chosen %). _(done Dec 22)_
- [x] Student attendance · Tap a student to see their day-by-day month, and mark several days In or Late at once. _(done Dec 22)_
- [x] Student attendance · Share monthly report as PDF or Excel (CSV). _(done Dec 22)_
- [x] Messages to parents · Write a message with a title and text. _(done Dec 22)_
- [x] Messages to parents · Audience: whole school, classes, sections or chosen students (up to 200). _(done Dec 22)_
- [x] Messages to parents · Attach up to 5 images. _(done Dec 22)_
- [x] Messages to parents · Confirm before sending, and protection against sending twice. _(done Dec 22)_
- [x] Messages to parents · History, with sent, failed and "without app" counts. Website messages are listed too. _(done Dec 22)_
- [x] Staff · Search staff by name, session, department or status. _(done Dec 22)_
- [x] Staff · Staff list, view details and edit details and photo. _(done Dec 22)_
- [x] Staff · Add staff with photo, form and preview (needs internet, no queue). _(done Dec 22)_
- [x] Staff · Active or Inactive option on the edit screen. _(done Dec 22)_
- [x] Staff · Call, WhatsApp or email staff from details, list and search. _(done Dec 22)_
- [x] Staff · Staff attendance report, daily and monthly, by department. _(done Dec 22)_
- [x] Staff · Share the staff monthly report as PDF or Excel. _(done Dec 22)_
- [x] Devices and logs · Device tab lists all school devices with status, last connected, last punch, today's punches and unregistered punches. _(done Dec 22)_
- [x] Devices and logs · "Not connecting" warning on a silent device. _(done Dec 22)_
- [x] Devices and logs · Device detail screen with its logs. _(done Dec 22)_
- [x] Devices and logs · Device logs by date, with search. _(done Dec 22)_
- [x] Devices and logs · "Unregistered cards only" filter, and register a student or staff member from a punch. _(done Dec 22)_
- [x] Devices and logs · Share device logs as PDF or Excel. _(done Dec 22)_
- [x] Devices and logs · Device status (last punch time). _(done Dec 22)_
- [x] Devices and logs · Pull down to refresh. _(done Dec 22)_
