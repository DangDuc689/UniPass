const endpoint = 'https://qvoqijkkplyhgoxmpmjr.supabase.co/auth/v1/verify';
const publicKey = 'SUPABASE_PUBLISHABLE_KEY_AT_BUILD';

// Chỉ gửi mã cho dự án UniPass. Không truy cập địa chỉ do URL bên ngoài cung cấp.
async function verifySignup(link) {
  let url;
  try {
    url = new URL(link.startsWith('https://') ? link : decodeURIComponent(link));
  } catch {
    return 'invalid';
  }
  const params = url.searchParams;
  const token = params.get('token');
  if (url.origin + url.pathname !== endpoint || url.username || url.password ||
      params.getAll('type').length !== 1 || !['signup', 'email'].includes(params.get('type')) ||
      params.getAll('token').length !== 1 || !token) return 'invalid';
  if (!publicKey.startsWith('sb_publishable_')) return 'unavailable';

  show('checking');
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 15000);
  try {
    const reply = await fetch(endpoint, {
      method: 'POST',
      headers: { apikey: publicKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ type: 'signup', token_hash: token }),
      credentials: 'omit',
      redirect: 'error',
      cache: 'no-store',
      signal: controller.signal
    });
    // Không lưu phiên trên web. Người dùng đăng nhập riêng trong Flutter.
    const result = await reply.json();
    if (reply.ok) return result.user?.email_confirmed_at ? 'success' : 'unavailable';
    if (result.error_code === 'otp_expired') return 'expired';
    return [400, 403, 422].includes(reply.status) ? 'invalid' : 'unavailable';
  } catch {
    return 'unavailable';
  } finally {
    clearTimeout(timer);
  }
}

async function confirmationState(search, hash) {
  if (!search && hash.startsWith('#confirmation=')) {
    return verifySignup(hash.slice('#confirmation='.length));
  }
  const query = new URLSearchParams(search);
  const fragment = new URLSearchParams(hash.slice(1));
  const params = new URLSearchParams([...query, ...fragment]);
  if (!params.size) return 'direct';

  // Lỗi ưu tiên hơn mã thành công, kể cả khi nằm ở phần khác của URL.
  if (params.getAll('error_code').includes('otp_expired')) return 'expired';
  if (['error', 'error_code', 'error_description'].some(key => params.has(key))) {
    return 'invalid';
  }
  if (params.has('type') && params.get('type') !== 'signup') return 'invalid';

  // Mã PKCE trong URL có thể tự tạo. Chỉ ứng dụng giữ code verifier.
  if (params.getAll('code').length === 1 && query.get('code')?.trim()) return 'pending';
  return 'invalid';
}

const messages = {
  checking: ['Đang xác nhận email…', 'Vui lòng chờ trong giây lát.'],
  success: ['Email đã được xác nhận!', 'Bạn có thể quay lại ứng dụng UniPass để đăng nhập.'],
  unavailable: ['Chưa kiểm tra được kết quả', 'Hãy thử đăng nhập vào UniPass. Nếu email chưa được xác nhận, hãy mở lại liên kết trong thư.'],
  pending: ['Quay lại UniPass để đăng nhập', 'Trang này không thể kiểm tra trạng thái xác nhận email. Hãy đăng nhập trong ứng dụng để tiếp tục.'],
  expired: ['Liên kết không còn hiệu lực', 'Liên kết có thể đã hết hạn, đã được dùng hoặc không hợp lệ. Hãy thử đăng nhập hoặc mở email xác nhận mới nhất.'],
  invalid: ['Liên kết không hợp lệ', 'Hãy mở lại liên kết đầy đủ trong email xác nhận của UniPass.']
};
function show(state) {
  if (state === 'direct') return;
  document.body.dataset.state = state;
  document.querySelector('h1').textContent = messages[state][0];
  document.querySelector('p').textContent = messages[state][1];
  document.querySelector('.art span').textContent = ['invalid', 'expired'].includes(state) ? '!' : 'i';
}

// Xóa liên kết khỏi thanh địa chỉ trước khi gọi Supabase.
function start() {
  const { search, hash, pathname } = location;
  if (search || hash) history.replaceState(null, '', pathname);
  confirmationState(search, hash).then(show);
}
start();
