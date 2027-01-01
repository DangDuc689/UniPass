// Trang chỉ giới thiệu ứng dụng, không đọc dữ liệu bài đăng.
const androidPackage = 'vn.teamunipass.unipass';
const listingPath = /^\/listing\/[0-9a-f-]{36}\/?$/i;

const isAndroid = /android/i.test(navigator.userAgent);
const isMobile = isAndroid || /iphone|ipad|mobile/i.test(navigator.userAgent);

document.querySelector('#desktop-hint').hidden = isMobile;

// Zalo, Messenger thường mở đường dẫn trong trình duyệt riêng nên App Links
// không chạy. Nút này dùng chính đường dẫn HTTPS và chỉ định ứng dụng UniPass.
if (isAndroid && listingPath.test(location.pathname)) {
  const button = document.querySelector('#open-app');
  // Nếu chưa cài ứng dụng, quay lại trang này kèm lời nhắc.
  const fallback = encodeURIComponent(
    `${location.origin}${location.pathname}#chua-mo-duoc`
  );
  button.href = `intent://${location.host}${location.pathname}` +
    `#Intent;scheme=https;package=${androidPackage};` +
    `S.browser_fallback_url=${fallback};end`;
  button.hidden = false;
}

function showNotOpened() {
  document.querySelector('#not-opened').hidden = location.hash !== '#chua-mo-duoc';
}
addEventListener('hashchange', showNotOpened);
showNotOpened();
