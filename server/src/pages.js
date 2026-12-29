const escape = (s) => s.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);

const page = (title, body) => `<!DOCTYPE html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title>
<style>body{font:16px/1.6 system-ui,sans-serif;max-width:42rem;margin:2rem auto;padding:0 1rem;color:#12302f}
h1,h2{color:#0b6e69;line-height:1.25}input,button{font:inherit;padding:.6rem;width:100%;box-sizing:border-box;margin:.3rem 0}
button{background:#a3341f;color:#fff;border:0;border-radius:.4rem}[dir=rtl]{border-top:1px solid #ccc;margin-top:3rem;padding-top:1rem}</style>
${body}</html>`;

export const privacyPage = ({ contactEmail, retentionDays }) => {
  const contact = contactEmail ? `<a href="mailto:${escape(contactEmail)}">${escape(contactEmail)}</a>` : 'the Awnak team';
  return page('Awnak privacy policy', `
<h1>Awnak privacy policy</h1>
<p>Awnak lets a caregiver see the location, alerts and wellness readings of a person who wears a paired watch.</p>
<h2>What we collect</h2>
<ul>
<li><b>Account:</b> your name, email address and an encrypted (hashed) password.</li>
<li><b>Watch:</b> its IMEI, the wearer name you type, battery level and connection times.</li>
<li><b>Location:</b> positions sent by the watch. Awnak does not read your phone's location.</li>
<li><b>Wellness:</b> heart rate, blood pressure, blood oxygen and steps measured by the watch.</li>
<li><b>Voice messages</b> recorded on the watch.</li>
<li><b>Settings you enter:</b> SOS numbers, contacts, the watch's phone number, reminders and safe zones.</li>
<li><b>Activity:</b> daily steps and an estimate of night rest based on movement.</li>
<li><b>Notification token</b> of your phone, to deliver alerts.</li>
</ul>
<h2>How it is used</h2>
<p>Only to show this information to the caregiver who paired the watch, to the caregivers they invite, and to send alerts. We do not sell it or use it for advertising.</p>
<h2>Who else handles it</h2>
<ul>
<li>Our hosting provider stores the data.</li>
<li>Google Firebase delivers notifications, which include the wearer name and the type of alert.</li>
<li>When GPS is not available, nearby Wi-Fi and cell tower identifiers may be sent to a location service to estimate the position. No name or account is included.</li>
<li>Maps are loaded from OpenStreetMap, which receives your phone's IP address and the map area you view.</li>
</ul>
<h2>Security</h2>
<p>Traffic between the app and our server is encrypted. The watch sends its data to our server over the mobile network without encryption, because its firmware does not document support for it.</p>
<h2>How long we keep it</h2>
<p>Location, wellness, alert and voice message history is deleted after ${retentionDays} days. Removing a watch deletes its data at once.</p>
<h2>Consent</h2>
<p>Only pair a watch when the wearer, or their legal guardian, has agreed to it.</p>
<h2>Deleting your account</h2>
<p>In the app, open Settings and choose Delete account, or use <a href="/delete-account">this page</a>.</p>
<h2>Not a medical or emergency service</h2>
<p>Readings are for reference only. Awnak does not replace emergency services. If the family chooses 911 as the last call, the watch itself dials it after the family's numbers; Awnak does not contact emergency services.</p>
<h2>Contact</h2><p>${contact}</p>`);
};

export const deletePage = ({ contactEmail }) => page('Delete your Awnak account', `
<h1>Delete your Awnak account</h1>
<p>This permanently deletes your account, your paired watches and all of their location, wellness and alert history.</p>
<form id="f"><label>Email<input name="email" type="email" required></label>
<label>Password<input name="password" type="password" required></label><button>Delete my account</button></form>
<p id="r" role="status"></p>
${contactEmail ? `<p>Forgot your password? Write to ${escape(contactEmail)} from the account's email address.</p>` : ''}
<script>f.onsubmit=async e=>{e.preventDefault();const x=await fetch('/api/delete-account',{method:'POST',body:JSON.stringify(Object.fromEntries(new FormData(f)))}).catch(()=>null);
r.textContent=x&&x.ok?'Your account has been deleted.':x&&x.status===403?'The email or password is wrong.':'Something went wrong. Please try again later.';if(x&&x.ok)f.remove()}</script>`);
