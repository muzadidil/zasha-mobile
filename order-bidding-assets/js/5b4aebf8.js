// Order Bidding screen — mockup model inDrive
// All copy in Indonesian. Colors locked to navy/gold per spec.

const COLORS = {
  navy: '#1F2F65',
  navyDark: '#172548',
  navyDarker: '#0F1A38',
  gold: '#C9A227',
  goldLight: '#E8C24A',
  bg: '#F0F3FA',
  ink: '#1A2240',
  inkSoft: '#4B5680',
  inkMute: '#8892B0',
  line: '#E2E7F2',
  white: '#fff',
};

const formatRp = (n) => 'Rp ' + n.toLocaleString('id-ID');

// ── Icon set (inline SVG, currentColor-aware) ────────────────────────────
const Icon = {
  back: (p) => (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" {...p}>
      <path d="M15 18l-6-6 6-6" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"/>
    </svg>
  ),
  plus: (p) => (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" {...p}>
      <path d="M12 5v14M5 12h14" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"/>
    </svg>
  ),
  minus: (p) => (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" {...p}>
      <path d="M5 12h14" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"/>
    </svg>
  ),
  chevron: ({ open, ...p }) => (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none"
      style={{ transition: 'transform .25s ease', transform: open ? 'rotate(180deg)' : 'none' }} {...p}>
      <path d="M6 9l6 6 6-6" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"/>
    </svg>
  ),
  pin: (p) => (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" {...p}>
      <path d="M12 22s7-7.5 7-13a7 7 0 10-14 0c0 5.5 7 13 7 13z" stroke="currentColor" strokeWidth="1.8"/>
      <circle cx="12" cy="9" r="2.5" stroke="currentColor" strokeWidth="1.8"/>
    </svg>
  ),
  crosshair: (p) => (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" {...p}>
      <circle cx="12" cy="12" r="3" stroke="currentColor" strokeWidth="1.8"/>
      <circle cx="12" cy="12" r="8" stroke="currentColor" strokeWidth="1.8"/>
      <path d="M12 2v3M12 19v3M2 12h3M19 12h3" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"/>
    </svg>
  ),
  search: (p) => (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" {...p}>
      <circle cx="11" cy="11" r="7" stroke="currentColor" strokeWidth="2.2"/>
      <path d="M20 20l-3.5-3.5" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round"/>
    </svg>
  ),
  radar: (p) => (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" {...p}>
      <circle cx="12" cy="12" r="9" stroke="currentColor" strokeWidth="1.8"/>
      <circle cx="12" cy="12" r="5" stroke="currentColor" strokeWidth="1.5" opacity=".6"/>
      <path d="M12 12L19 5" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round"/>
      <circle cx="12" cy="12" r="1.6" fill="currentColor"/>
    </svg>
  ),
  check: (p) => (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" {...p}>
      <path d="M5 12l5 5L20 7" stroke="currentColor" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round"/>
    </svg>
  ),
  info: (p) => (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" {...p}>
      <circle cx="12" cy="12" r="9" stroke="currentColor" strokeWidth="1.8"/>
      <path d="M12 11v6M12 7.5v.5" stroke="currentColor" strokeWidth="2" strokeLinecap="round"/>
    </svg>
  ),
  wallet: (p) => (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" {...p}>
      <rect x="3" y="6" width="18" height="13" rx="2" stroke="currentColor" strokeWidth="1.8"/>
      <path d="M16 13h2" stroke="currentColor" strokeWidth="2" strokeLinecap="round"/>
      <path d="M3 9h18" stroke="currentColor" strokeWidth="1.8"/>
    </svg>
  ),
  clock: (p) => (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" {...p}>
      <circle cx="12" cy="12" r="9" stroke="currentColor" strokeWidth="1.8"/>
      <path d="M12 7v5l3 2" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"/>
    </svg>
  ),
  route: (p) => (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" {...p}>
      <circle cx="6" cy="6" r="2.5" stroke="currentColor" strokeWidth="1.8"/>
      <circle cx="18" cy="18" r="2.5" stroke="currentColor" strokeWidth="1.8"/>
      <path d="M6 8.5v3a4 4 0 004 4h4a4 4 0 014 0" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" fill="none"/>
    </svg>
  ),
};

// ── Header (navy gradient, ringkas — bukan home) ─────────────────────────
function Header({ onBack }) {
  return (
    <div style={{
      position: 'relative',
      background: `linear-gradient(160deg, ${COLORS.navy} 0%, ${COLORS.navyDark} 100%)`,
      color: COLORS.white,
      padding: '58px 20px 20px',
      borderBottomLeftRadius: 24,
      borderBottomRightRadius: 24,
      overflow: 'hidden',
      display: 'flex', alignItems: 'center', gap: 14,
    }}>
      <button onClick={onBack} style={{
        appearance: 'none', border: 'none',
        background: 'rgba(255,255,255,0.12)',
        backdropFilter: 'blur(8px)',
        WebkitBackdropFilter: 'blur(8px)',
        width: 38, height: 38, borderRadius: 12,
        color: COLORS.white,
        display: 'flex', alignItems: 'center', justifyContent: 'center',
        cursor: 'pointer', flexShrink: 0,
      }}>
        <Icon.back/>
      </button>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 17, fontWeight: 700, lineHeight: 1.2 }}>Buat Pesanan</div>
        <div style={{ fontSize: 12, opacity: 0.7, marginTop: 2 }}>Atur tawaranmu</div>
      </div>
    </div>
  );
}

// ── Section title ────────────────────────────────────────────────────────
function SectionLabel({ step, children, hint }) {
  return (
    <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 10 }}>
      <span style={{
        fontSize: 11, fontWeight: 700, color: COLORS.gold,
        background: '#FFF8E2', padding: '3px 8px', borderRadius: 6,
        letterSpacing: 0.5,
      }}>STEP {step}</span>
      <span style={{ fontSize: 14, fontWeight: 700, color: COLORS.ink }}>{children}</span>
      {hint && <span style={{ fontSize: 11, color: COLORS.inkMute, marginLeft: 'auto' }}>{hint}</span>}
    </div>
  );
}

// ── Card wrapper ─────────────────────────────────────────────────────────
function Card({ children, style }) {
  return (
    <div style={{
      background: COLORS.white,
      borderRadius: 18,
      boxShadow: '0 1px 2px rgba(23,37,72,0.04), 0 8px 24px rgba(23,37,72,0.06)',
      border: `1px solid ${COLORS.line}`,
      ...style,
    }}>{children}</div>
  );
}

// ── Kategori (read-only title, sudah dipilih di Home) ────────────────────
function KategoriTitle({ emoji, nama }) {
  return (
    <div style={{
      display: 'flex', alignItems: 'center', gap: 12,
      padding: '4px 4px 0',
    }}>
      <span style={{ fontSize: 28, lineHeight: 1 }}>{emoji}</span>
      <div>
        <div style={{ fontSize: 11, color: COLORS.inkMute, fontWeight: 600, letterSpacing: 0.4 }}>KATEGORI DIPILIH</div>
        <div style={{ fontSize: 22, fontWeight: 800, color: COLORS.ink, marginTop: 2, lineHeight: 1.2 }}>{nama}</div>
      </div>
    </div>
  );
}

// ── Detail collapsible ───────────────────────────────────────────────────
function DetailOrder({ open, onToggle, judul, deskripsi, onJudul, onDeskripsi }) {
  return (
    <Card style={{ overflow: 'hidden' }}>
      <button onClick={onToggle} style={{
        appearance: 'none', border: 'none', background: 'transparent',
        width: '100%', padding: '14px 16px',
        display: 'flex', alignItems: 'center', gap: 12, cursor: 'pointer',
      }}>
        <div style={{
          width: 32, height: 32, borderRadius: 10,
          background: open ? COLORS.navy : '#EEF2FC',
          color: open ? COLORS.white : COLORS.navy,
          display: 'flex', alignItems: 'center', justifyContent: 'center',
          transition: 'background .2s',
        }}>
          <Icon.plus style={{ transition: 'transform .25s', transform: open ? 'rotate(45deg)' : 'none' }}/>
        </div>
        <div style={{ flex: 1, textAlign: 'left' }}>
          <div style={{ fontSize: 14, fontWeight: 600, color: COLORS.ink }}>Detail order</div>
          <div style={{ fontSize: 12, color: COLORS.inkMute, marginTop: 1 }}>
            {open ? 'Tutup' : 'Opsional — judul & deskripsi tambahan'}
          </div>
        </div>
        <Icon.chevron open={open} style={{ color: COLORS.inkMute }}/>
      </button>
      <div style={{
        maxHeight: open ? 280 : 0,
        opacity: open ? 1 : 0,
        transition: 'max-height .3s ease, opacity .25s ease',
        overflow: 'hidden',
      }}>
        <div style={{ padding: '4px 16px 18px', display: 'flex', flexDirection: 'column', gap: 10 }}>
          <input
            value={judul || ''}
            onChange={(e) => onJudul(e.target.value)}
            placeholder="Judul singkat (opsional)"
            style={{
              border: `1px solid ${COLORS.line}`, background: COLORS.bg,
              borderRadius: 12, padding: '12px 14px',
              fontSize: 14, color: COLORS.ink, outline: 'none',
              fontFamily: 'inherit',
            }}/>
          <textarea
            value={deskripsi || ''}
            onChange={(e) => onDeskripsi(e.target.value)}
            placeholder="Detail tambahan (opsional)"
            rows={3}
            style={{
              border: `1px solid ${COLORS.line}`, background: COLORS.bg,
              borderRadius: 12, padding: '12px 14px',
              fontSize: 14, color: COLORS.ink, outline: 'none',
              fontFamily: 'inherit', resize: 'none',
            }}/>
        </div>
      </div>
    </Card>
  );
}

// ── Pulse animation keyframes (injected once) ────────────────────────────
function PulseStyles() {
  return (
    <style>{`
      @keyframes zash-pulse {
        0%   { transform: scale(0.6); opacity: 0.55; }
        100% { transform: scale(1.9); opacity: 0; }
      }
      @keyframes zash-pulse-fast {
        0%   { transform: scale(0.7); opacity: 0.45; }
        100% { transform: scale(1.6); opacity: 0; }
      }
      @keyframes zash-radar-sweep {
        0% { transform: rotate(0deg); }
        100% { transform: rotate(360deg); }
      }
      @keyframes zash-fade-in {
        from { opacity: 0; transform: translateY(8px); }
        to   { opacity: 1; transform: none; }
      }
      @keyframes zash-step-in {
        from { opacity: 0; transform: translateY(14px); }
        to   { opacity: 1; transform: none; }
      }
      @keyframes zash-offer-in {
        from { opacity: 0; transform: translateY(20px) scale(.97); }
        to   { opacity: 1; transform: none; }
      }
      @keyframes zash-pop-in {
        0%   { opacity: 0; transform: scale(.4); }
        60%  { opacity: 1; transform: scale(1.08); }
        100% { transform: scale(1); }
      }
      @keyframes zash-blink {
        0%, 100% { opacity: 1; }
        50%      { opacity: 0.25; }
      }
    `}</style>
  );
}

// ── Tujuan picker (2 opsi) ───────────────────────────────────────────────
function TujuanPicker({ value, onChange, alamatTersimpan, estimasi, showEstimasi }) {
  const isStored = value === 'tersimpan';
  const isLive = value === 'lokasi_saat_ini';
  return (
    <div style={{ display: 'flex', gap: 10 }}>
      {/* Tersimpan */}
      <button onClick={() => onChange('tersimpan')} style={{
        flex: 1.35, appearance: 'none', cursor: 'pointer',
        background: COLORS.white,
        border: `2px solid ${isStored ? COLORS.navy : COLORS.line}`,
        borderRadius: 18, padding: 14,
        textAlign: 'left', position: 'relative',
        boxShadow: isStored
          ? `0 0 0 4px ${COLORS.navy}14, 0 6px 16px rgba(23,37,72,0.08)`
          : '0 1px 2px rgba(23,37,72,0.04)',
        transition: 'all .2s',
      }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
          <div style={{
            width: 30, height: 30, borderRadius: 10,
            background: isStored ? COLORS.navy : '#EEF2FC',
            color: isStored ? COLORS.white : COLORS.navy,
            display: 'flex', alignItems: 'center', justifyContent: 'center',
          }}>
            <Icon.pin/>
          </div>
          <span style={{
            fontSize: 9, fontWeight: 800, letterSpacing: 0.6,
            color: COLORS.gold, background: '#FFF8E2',
            padding: '3px 6px', borderRadius: 5,
          }}>DEFAULT</span>
          {isStored && (
            <div style={{
              marginLeft: 'auto',
              width: 20, height: 20, borderRadius: '50%',
              background: COLORS.navy, color: COLORS.white,
              display: 'flex', alignItems: 'center', justifyContent: 'center',
            }}><Icon.check/></div>
          )}
        </div>
        <div style={{ fontSize: 13, fontWeight: 700, color: COLORS.ink }}>Alamat tersimpan</div>
        <div style={{
          fontSize: 11, color: COLORS.inkSoft, marginTop: 4,
          lineHeight: 1.4,
          display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical',
          overflow: 'hidden',
        }}>{alamatTersimpan}</div>
        {showEstimasi && (
          <div style={{
            display: 'flex', gap: 8, marginTop: 10, paddingTop: 10,
            borderTop: `1px dashed ${COLORS.line}`,
            fontSize: 10, color: COLORS.inkMute,
          }}>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3 }}>
              <Icon.route/> {estimasi.jarak}
            </span>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3 }}>
              <Icon.clock/> {estimasi.waktu}
            </span>
          </div>
        )}
      </button>

      {/* Lokasi saat ini */}
      <button onClick={() => onChange('lokasi_saat_ini')} style={{
        flex: 1, appearance: 'none', cursor: 'pointer',
        background: isLive
          ? `linear-gradient(160deg, ${COLORS.navy}, ${COLORS.navyDark})`
          : COLORS.white,
        color: isLive ? COLORS.white : COLORS.ink,
        border: `2px solid ${isLive ? COLORS.navy : COLORS.line}`,
        borderRadius: 18, padding: 14,
        textAlign: 'left', position: 'relative',
        boxShadow: isLive
          ? `0 6px 18px rgba(31,47,101,0.28)`
          : '0 1px 2px rgba(23,37,72,0.04)',
        transition: 'all .2s',
        display: 'flex', flexDirection: 'column', alignItems: 'center',
        justifyContent: 'center',
      }}>
        {isLive && (
          <div style={{
            position: 'absolute', top: 10, right: 10,
            width: 20, height: 20, borderRadius: '50%',
            background: COLORS.gold, color: COLORS.navyDark,
            display: 'flex', alignItems: 'center', justifyContent: 'center',
          }}><Icon.check/></div>
        )}
        {/* Pulse container */}
        <div style={{ position: 'relative', width: 56, height: 56, marginTop: 4 }}>
          <div style={{
            position: 'absolute', inset: 0, borderRadius: '50%',
            background: isLive ? '#7BD1FF' : '#3B82F6',
            animation: 'zash-pulse 1.8s ease-out infinite',
          }}/>
          <div style={{
            position: 'absolute', inset: 0, borderRadius: '50%',
            background: isLive ? '#7BD1FF' : '#3B82F6',
            animation: 'zash-pulse-fast 1.8s ease-out infinite',
            animationDelay: '.6s',
          }}/>
          <div style={{
            position: 'absolute', inset: 12, borderRadius: '50%',
            background: isLive
              ? `radial-gradient(circle at 30% 30%, #7BD1FF, #3B82F6)`
              : `radial-gradient(circle at 30% 30%, #5FA8FF, #1D4ED8)`,
            color: COLORS.white,
            display: 'flex', alignItems: 'center', justifyContent: 'center',
            boxShadow: '0 4px 10px rgba(29,78,216,0.45)',
          }}><Icon.crosshair/></div>
        </div>
        <div style={{ fontSize: 12, fontWeight: 700, marginTop: 10 }}>Lokasi saat ini</div>
        <div style={{ fontSize: 10, opacity: isLive ? 0.85 : 0.6, marginTop: 2 }}>GPS aktif</div>
      </button>
    </div>
  );
}

// ── Harga tawaran card ───────────────────────────────────────────────────
function HargaCard({ harga, minimum, onPlus, onMinus, step, quickChips, onChip }) {
  const atMin = harga <= minimum;
  return (
    <div style={{
      borderRadius: 22, padding: '20px 18px 22px',
      background: `linear-gradient(150deg, ${COLORS.navy} 0%, ${COLORS.navyDark} 100%)`,
      color: COLORS.white,
      position: 'relative', overflow: 'hidden',
      boxShadow: '0 10px 28px rgba(23,37,72,0.22)',
    }}>
      {/* gold accent */}
      <div style={{
        position: 'absolute', right: -50, bottom: -50, width: 160, height: 160,
        borderRadius: '50%',
        background: `radial-gradient(circle, ${COLORS.gold}33 0%, transparent 70%)`,
      }}/>
      <div style={{ position: 'relative' }}>
        <div style={{
          display: 'flex', alignItems: 'center', gap: 6,
          fontSize: 11, fontWeight: 600, opacity: 0.75, letterSpacing: 0.3,
        }}>
          <span style={{ color: COLORS.goldLight }}>●</span> HARGA TAWARANMU
        </div>

        <div style={{
          display: 'flex', alignItems: 'center', justifyContent: 'space-between',
          gap: 12, marginTop: 14,
        }}>
          <button onClick={onMinus} disabled={atMin} style={{
            appearance: 'none', border: 'none', cursor: atMin ? 'not-allowed' : 'pointer',
            width: 46, height: 46, borderRadius: '50%',
            background: atMin ? 'rgba(255,255,255,0.08)' : 'rgba(255,255,255,0.18)',
            color: atMin ? 'rgba(255,255,255,0.3)' : COLORS.white,
            display: 'flex', alignItems: 'center', justifyContent: 'center',
            transition: 'all .15s', flexShrink: 0,
            border: `1px solid ${atMin ? 'transparent' : 'rgba(255,255,255,0.25)'}`,
          }}>
            <Icon.minus/>
          </button>

          <div style={{ flex: 1, textAlign: 'center' }}>
            <div key={harga} style={{
              fontSize: 32, fontWeight: 800, letterSpacing: -0.5,
              animation: 'zash-fade-in .2s ease',
            }}>{formatRp(harga)}</div>
            <div style={{
              fontSize: 10, opacity: 0.7, marginTop: 4,
              display: 'inline-flex', alignItems: 'center', gap: 4,
            }}>
              <Icon.info/> Min. {formatRp(minimum)} · kelipatan {formatRp(step)}
            </div>
          </div>

          <button onClick={onPlus} style={{
            appearance: 'none', border: 'none', cursor: 'pointer',
            width: 46, height: 46, borderRadius: '50%',
            background: COLORS.gold,
            color: COLORS.navyDark,
            display: 'flex', alignItems: 'center', justifyContent: 'center',
            boxShadow: '0 4px 10px rgba(201,162,39,0.45)',
            flexShrink: 0,
          }}>
            <Icon.plus/>
          </button>
        </div>

        {/* Quick chips (tweakable) */}
        {quickChips && (
          <div style={{
            display: 'flex', gap: 6, marginTop: 14, justifyContent: 'center',
            flexWrap: 'wrap',
          }}>
            {[5000, 10000, 25000].map(v => (
              <button key={v} onClick={() => onChip(v)} style={{
                appearance: 'none', cursor: 'pointer',
                background: 'rgba(255,255,255,0.1)',
                color: COLORS.white,
                border: '1px solid rgba(255,255,255,0.2)',
                padding: '6px 12px', borderRadius: 999,
                fontSize: 11, fontWeight: 600,
                fontFamily: 'inherit',
              }}>+ Rp {(v/1000)}k</button>
            ))}
          </div>
        )}

        <div style={{
          marginTop: 14, padding: '8px 12px',
          background: 'rgba(255,255,255,0.08)',
          border: '1px solid rgba(255,255,255,0.12)',
          borderRadius: 10,
          fontSize: 11, opacity: 0.9, lineHeight: 1.4,
          display: 'flex', gap: 6, alignItems: 'flex-start',
        }}>
          <span style={{ marginTop: 1 }}><Icon.info/></span>
          <span>Mitra bisa <strong>terima</strong> atau <strong>tawar balik</strong>. Tawaran lebih tinggi biasanya lebih cepat dapat mitra.</span>
        </div>
      </div>
    </div>
  );
}

// ── Payment row (tweakable) ──────────────────────────────────────────────
function PaymentRow({ value, onChange }) {
  const opts = [
    { id: 'cash', label: 'Tunai' },
    { id: 'zashpay', label: 'ZashPay' },
  ];
  return (
    <Card style={{ padding: '12px 14px', display: 'flex', alignItems: 'center', gap: 12 }}>
      <div style={{
        width: 36, height: 36, borderRadius: 10,
        background: '#EEF2FC', color: COLORS.navy,
        display: 'flex', alignItems: 'center', justifyContent: 'center',
      }}><Icon.wallet/></div>
      <div style={{ flex: 1 }}>
        <div style={{ fontSize: 11, color: COLORS.inkMute, fontWeight: 600 }}>METODE BAYAR</div>
        <div style={{ fontSize: 14, fontWeight: 600, color: COLORS.ink, marginTop: 1 }}>
          {opts.find(o => o.id === value).label}
        </div>
      </div>
      <div style={{ display: 'flex', background: COLORS.bg, padding: 3, borderRadius: 10 }}>
        {opts.map(o => (
          <button key={o.id} onClick={() => onChange(o.id)} style={{
            appearance: 'none', border: 'none', cursor: 'pointer',
            padding: '6px 12px', borderRadius: 8,
            fontSize: 11, fontWeight: 700,
            background: value === o.id ? COLORS.navy : 'transparent',
            color: value === o.id ? COLORS.white : COLORS.inkSoft,
            fontFamily: 'inherit',
          }}>{o.label}</button>
        ))}
      </div>
    </Card>
  );
}

// ── Searching dialog (modal) ─────────────────────────────────────────────
function SearchingModal({ open, harga, onClose }) {
  if (!open) return null;
  return (
    <div style={{
      position: 'absolute', inset: 0, zIndex: 100,
      background: 'rgba(15,26,56,0.45)',
      backdropFilter: 'blur(4px)', WebkitBackdropFilter: 'blur(4px)',
      display: 'flex', alignItems: 'center', justifyContent: 'center',
      padding: 24, animation: 'zash-fade-in .2s ease',
    }}>
      <div style={{
        background: COLORS.white, borderRadius: 24, padding: 24,
        width: '100%', textAlign: 'center',
        boxShadow: '0 20px 60px rgba(0,0,0,0.25)',
      }}>
        <div style={{
          width: 96, height: 96, margin: '4px auto 18px',
          position: 'relative',
        }}>
          {/* radar rings */}
          {[0, 1, 2].map(i => (
            <div key={i} style={{
              position: 'absolute', inset: 0, borderRadius: '50%',
              border: `2px solid ${COLORS.navy}`,
              animation: 'zash-pulse 2s ease-out infinite',
              animationDelay: `${i * 0.6}s`,
              opacity: 0.5,
            }}/>
          ))}
          <div style={{
            position: 'absolute', inset: 24, borderRadius: '50%',
            background: COLORS.navy, color: COLORS.gold,
            display: 'flex', alignItems: 'center', justifyContent: 'center',
          }}>
            <Icon.radar/>
          </div>
        </div>
        <div style={{ fontSize: 18, fontWeight: 700, color: COLORS.ink }}>Mencari mitra…</div>
        <div style={{ fontSize: 13, color: COLORS.inkSoft, marginTop: 6, lineHeight: 1.5 }}>
          Tawaran <strong style={{ color: COLORS.navy }}>{formatRp(harga)}</strong> dikirim ke mitra terdekat.
          Mereka bisa terima atau tawar balik.
        </div>
        <button onClick={onClose} style={{
          marginTop: 20, appearance: 'none', cursor: 'pointer',
          background: COLORS.bg, color: COLORS.ink,
          border: 'none', padding: '12px 24px', borderRadius: 12,
          fontSize: 14, fontWeight: 600, width: '100%',
          fontFamily: 'inherit',
        }}>Batalkan pencarian</button>
      </div>
    </div>
  );
}

// ── Step CTA button (Lanjut) ─────────────────────────────────────────────
function StepCTA({ children, onClick, variant = 'navy', disabled }) {
  const isGold = variant === 'gold';
  return (
    <button onClick={onClick} disabled={disabled} style={{
      width: '100%', appearance: 'none',
      cursor: disabled ? 'not-allowed' : 'pointer',
      background: disabled
        ? '#D9DEEC'
        : isGold
          ? `linear-gradient(135deg, ${COLORS.goldLight} 0%, ${COLORS.gold} 100%)`
          : COLORS.navy,
      color: disabled ? '#8892B0' : isGold ? COLORS.navyDark : COLORS.white,
      border: 'none', padding: '14px 20px', borderRadius: 14,
      fontSize: 15, fontWeight: 700, letterSpacing: 0.2,
      display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8,
      boxShadow: disabled
        ? 'none'
        : isGold
          ? '0 10px 24px rgba(201,162,39,0.4), inset 0 1px 0 rgba(255,255,255,0.5)'
          : '0 6px 16px rgba(31,47,101,0.25)',
      fontFamily: 'inherit',
      transition: 'all .15s',
    }}>{children}</button>
  );
}

// ── Locked step preview (dimmed, not yet unlocked) ───────────────────────
function LockedPlaceholder({ step, label }) {
  return (
    <div style={{
      background: 'rgba(255,255,255,0.5)',
      border: `1.5px dashed ${COLORS.line}`,
      borderRadius: 16, padding: '18px 16px',
      display: 'flex', alignItems: 'center', gap: 12,
      opacity: 0.7,
    }}>
      <div style={{
        width: 32, height: 32, borderRadius: '50%',
        background: COLORS.bg, color: COLORS.inkMute,
        display: 'flex', alignItems: 'center', justifyContent: 'center',
        fontSize: 13, fontWeight: 700,
        border: `1px solid ${COLORS.line}`,
      }}>{step}</div>
      <div style={{ flex: 1 }}>
        <div style={{ fontSize: 13, fontWeight: 600, color: COLORS.inkSoft }}>{label}</div>
        <div style={{ fontSize: 11, color: COLORS.inkMute, marginTop: 2 }}>Selesaikan langkah sebelumnya dulu</div>
      </div>
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
        <rect x="5" y="11" width="14" height="10" rx="2" stroke={COLORS.inkMute} strokeWidth="1.8"/>
        <path d="M8 11V7a4 4 0 018 0v4" stroke={COLORS.inkMute} strokeWidth="1.8"/>
      </svg>
    </div>
  );
}

// ── Step wrapper (fade-in when unlocked) ─────────────────────────────────
function StepBlock({ children, animKey }) {
  return (
    <div key={animKey} style={{ animation: 'zash-step-in .35s cubic-bezier(.2,.7,.2,1) both' }}>
      {children}
    </div>
  );
}

// ── Step header with status pill (Done check / current) ──────────────────
function SectionLabelV2({ step, children, hint, done }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 10 }}>
      <div style={{
        width: 24, height: 24, borderRadius: '50%',
        background: done ? COLORS.navy : COLORS.gold,
        color: done ? COLORS.white : COLORS.navyDark,
        display: 'flex', alignItems: 'center', justifyContent: 'center',
        fontSize: 11, fontWeight: 800,
      }}>{done ? <Icon.check/> : step}</div>
      <span style={{ fontSize: 14, fontWeight: 700, color: COLORS.ink }}>{children}</span>
      {hint && <span style={{ fontSize: 11, color: COLORS.inkMute, marginLeft: 'auto' }}>{hint}</span>}
    </div>
  );
}

// ── Main screen ──────────────────────────────────────────────────────────
function OrderBiddingScreen({ tweaks }) {
  const [harga, setHarga] = React.useState(15000);
  const minimum = 15000;
  const step = 5000;
  const [tujuan, setTujuan] = React.useState(null); // null sampai user pilih
  const [showDetail, setShowDetail] = React.useState(false);
  const [judul, setJudul] = React.useState('');
  const [deskripsi, setDeskripsi] = React.useState('');
  // Mode deskripsi: 'rincian' (text) atau 'tabel' (rows). Hanya satu yang valid.
  const [detailMode, setDetailMode] = React.useState('rincian');
  const [tabelRows, setTabelRows] = React.useState([{ id: 1, ket: '', nom: '' }]);
  const [payment, setPayment] = React.useState('cash');
  const [searching, setSearching] = React.useState(false);

  // Helpers tabel
  const addRow = () => setTabelRows(rs => [...rs, { id: Date.now(), ket: '', nom: '' }]);
  const updateRow = (id, field, val) =>
    setTabelRows(rs => rs.map(r => r.id === id ? { ...r, [field]: val } : r));
  const removeRow = (id) => setTabelRows(rs => rs.length > 1 ? rs.filter(r => r.id !== id) : rs);
  const totalTabel = tabelRows.reduce((s, r) => s + (parseInt(r.nom || '0', 10) || 0), 0);

  // Preview untuk header collapsible
  const detailPreview = (() => {
    if (judul) return judul;
    if (detailMode === 'rincian' && deskripsi) return deskripsi;
    if (detailMode === 'tabel') {
      const filled = tabelRows.filter(r => r.ket || r.nom);
      if (filled.length > 0) return `${filled.length} item · ${formatRp(totalTabel)}`;
    }
    return null;
  })();

  // Label tujuan untuk tampilan di BiddingScreen
  const tujuanLabel = tujuan === 'lokasi_saat_ini'
    ? 'Lokasi saat ini (GPS)'
    : 'Rumah — Jl. Soekarno Hatta, Jember';

  // Progressive disclosure: hanya Lokasi yang aktif dari awal.
  // Kategori sudah dipilih di Home — di sini cuma display, bukan step.
  // Step 1 = Lokasi, Step 2 = Payment (jika ON) atau Harga, dst.
  const [currentStep, setCurrentStep] = React.useState(1);

  // Compact mode: setelah pilih alamat, sembunyikan kategori + detail tambahan
  // ke "summary bar" di atas yang bisa di-expand lagi via chevron.
  const [compactHeader, setCompactHeader] = React.useState(false);

  const onPlus = () => setHarga(h => h + step);
  const onMinus = () => setHarga(h => Math.max(minimum, h - step));
  const onChip = (v) => setHarga(h => h + v);

  const advance = (to) => setCurrentStep(s => Math.max(s, to));

  // Auto-advance: tujuan dipilih → buka step berikutnya + collapse detail ke atas
  const handleTujuan = (val) => {
    setTujuan(val);
    advance(2);
    setCompactHeader(true);
  };

  // Auto-advance: payment dipilih → buka harga
  const handlePayment = (val) => {
    setPayment(val);
    advance(3);
  };

  const totalSteps = tweaks.showPayment ? 3 : 2;
  const hargaStep = tweaks.showPayment ? 3 : 2;

  // ── Setelah tap "Cari Mitra" → takeover ke BiddingScreen ──
  if (searching) {
    return (
      <BiddingScreen
        kategoriEmoji="🍜"
        kategoriNama="Jasa Antar Makanan"
        tujuanLabel={tujuanLabel}
        customerBid={harga}
        minimum={minimum}
        step={step}
        onPlus={onPlus}
        onMinus={onMinus}
        onChip={onChip}
        quickChips={tweaks.quickChips}
        onCancel={() => setSearching(false)}
      />
    );
  }

  const box1Filled = !!tujuan; // Box 1 dianggap "terisi" kalau lokasi sudah dipilih

  return (
    <div style={{
      background: COLORS.bg, minHeight: '100%',
      position: 'relative', paddingBottom: box1Filled ? 110 : 24,
    }}>
      <PulseStyles/>
      <Header onBack={() => alert('Kembali ke Home (dummy)')}/>

      {/* Kategori + chevron toggle (kategori jadi compact saat alamat sudah dipilih) */}
      <div style={{ padding: compactHeader ? '14px 16px 0' : '18px 16px 0' }}>
        <div style={{
          display: 'flex', alignItems: 'center', gap: 10,
          transition: 'all .3s ease',
        }}>
          <span style={{
            fontSize: compactHeader ? 22 : 28,
            lineHeight: 1, transition: 'font-size .3s ease',
          }}>🍜</span>
          <div style={{ flex: 1, minWidth: 0 }}>
            {!compactHeader && (
              <div style={{ fontSize: 11, color: COLORS.inkMute, fontWeight: 600, letterSpacing: 0.4 }}>KATEGORI DIPILIH</div>
            )}
            <div style={{
              fontSize: compactHeader ? 15 : 22,
              fontWeight: compactHeader ? 700 : 800,
              color: COLORS.ink,
              marginTop: compactHeader ? 0 : 2,
              lineHeight: 1.2,
              transition: 'font-size .3s ease',
              whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis',
            }}>Jasa Antar Makanan</div>
          </div>
          {/* Chevron toggle — hanya muncul setelah alamat dipilih */}
          {box1Filled && (
            <button onClick={() => setCompactHeader(c => !c)} style={{
              appearance: 'none', border: `1px solid ${COLORS.line}`,
              background: COLORS.white, color: COLORS.inkSoft,
              width: 32, height: 32, borderRadius: 10,
              display: 'flex', alignItems: 'center', justifyContent: 'center',
              cursor: 'pointer', flexShrink: 0,
              fontFamily: 'inherit',
            }} title={compactHeader ? 'Tampilkan detail' : 'Sembunyikan detail'}>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none"
                style={{ transition: 'transform .3s ease', transform: compactHeader ? 'none' : 'rotate(180deg)' }}>
                <path d="M6 9l6 6 6-6" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"/>
              </svg>
            </button>
          )}
        </div>
      </div>

      <div style={{
        padding: '18px 16px 6px',
        display: 'flex', flexDirection: 'column', gap: 14,
      }}>

        {/* ─── BOX 1: Detail Pesanan + Lokasi Tujuan ─────────────────── */}
        <Card style={{ overflow: 'hidden' }}>
          {/* Box header — disembunyikan saat compactHeader */}
          {!compactHeader && (
            <div style={{
              padding: '14px 16px 10px',
              display: 'flex', alignItems: 'center', gap: 10,
              borderBottom: `1px solid ${COLORS.line}`,
              animation: 'zash-fade-in .25s ease',
            }}>
              <div style={{
                width: 26, height: 26, borderRadius: '50%',
                background: box1Filled ? COLORS.navy : COLORS.gold,
                color: box1Filled ? COLORS.white : COLORS.navyDark,
                display: 'flex', alignItems: 'center', justifyContent: 'center',
                fontSize: 11, fontWeight: 800,
              }}>{box1Filled ? <Icon.check/> : '1'}</div>
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 14, fontWeight: 700, color: COLORS.ink }}>Detail Pesanan</div>
                <div style={{ fontSize: 11, color: COLORS.inkMute, marginTop: 1 }}>Atur tujuan & detail tambahan</div>
              </div>
            </div>
          )}

          {/* Detail tambahan collapsible — disembunyikan saat compactHeader */}
          {!compactHeader && (
            <div style={{ padding: '4px 16px 0', animation: 'zash-fade-in .25s ease' }}>
            <button onClick={() => setShowDetail(s => !s)} style={{
              appearance: 'none', border: 'none', background: 'transparent',
              width: '100%', padding: '12px 0',
              display: 'flex', alignItems: 'center', gap: 10, cursor: 'pointer',
            }}>
              <div style={{
                width: 28, height: 28, borderRadius: 8,
                background: showDetail ? COLORS.navy : '#EEF2FC',
                color: showDetail ? COLORS.white : COLORS.navy,
                display: 'flex', alignItems: 'center', justifyContent: 'center',
                transition: 'background .2s',
              }}>
                <Icon.plus style={{ transition: 'transform .25s', transform: showDetail ? 'rotate(45deg)' : 'none' }}/>
              </div>
              <div style={{ flex: 1, textAlign: 'left' }}>
                <div style={{ fontSize: 13, fontWeight: 600, color: COLORS.ink }}>
                  {detailPreview ? 'Detail tambahan' : 'Tambah detail (opsional)'}
                </div>
                {detailPreview && !showDetail && (
                  <div style={{
                    fontSize: 11, color: COLORS.inkMute, marginTop: 1,
                    whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis',
                    maxWidth: 220,
                  }}>{detailPreview}</div>
                )}
              </div>
              <Icon.chevron open={showDetail} style={{ color: COLORS.inkMute }}/>
            </button>
            <div style={{
              maxHeight: showDetail ? 720 : 0,
              opacity: showDetail ? 1 : 0,
              transition: 'max-height .35s ease, opacity .25s ease',
              overflow: 'hidden',
            }}>
              <div style={{ padding: '0 0 14px', display: 'flex', flexDirection: 'column', gap: 10 }}>
                {/* Judul (selalu tampil) */}
                <input
                  value={judul} onChange={(e) => setJudul(e.target.value)}
                  placeholder="Judul singkat (opsional)"
                  style={{
                    border: `1px solid ${COLORS.line}`, background: COLORS.bg,
                    borderRadius: 10, padding: '10px 12px',
                    fontSize: 13, color: COLORS.ink, outline: 'none',
                    fontFamily: 'inherit',
                  }}/>

                {/* Mode switcher */}
                <div>
                  <div style={{
                    display: 'flex', background: COLORS.bg,
                    padding: 3, borderRadius: 10,
                  }}>
                    {[
                      { id: 'rincian', label: 'Rincian', sub: 'Teks bebas' },
                      { id: 'tabel', label: 'Tabel', sub: 'Per item + nominal' },
                    ].map(opt => {
                      const active = detailMode === opt.id;
                      return (
                        <button key={opt.id} onClick={() => setDetailMode(opt.id)} style={{
                          flex: 1, appearance: 'none', cursor: 'pointer',
                          background: active ? COLORS.white : 'transparent',
                          color: active ? COLORS.ink : COLORS.inkSoft,
                          border: 'none', padding: '8px 6px', borderRadius: 8,
                          fontFamily: 'inherit',
                          boxShadow: active ? '0 2px 6px rgba(23,37,72,0.08)' : 'none',
                          transition: 'all .15s',
                        }}>
                          <div style={{ fontSize: 12, fontWeight: 700 }}>{opt.label}</div>
                          <div style={{ fontSize: 9, fontWeight: 500, color: active ? COLORS.inkMute : COLORS.inkMute, marginTop: 1 }}>{opt.sub}</div>
                        </button>
                      );
                    })}
                  </div>
                  <div style={{
                    fontSize: 10, color: COLORS.inkMute, marginTop: 6,
                    display: 'flex', alignItems: 'center', gap: 4,
                  }}>
                    <Icon.info/>
                    <span>Hanya salah satu yang akan dipakai (sesuai mode aktif)</span>
                  </div>
                </div>

                {/* Rincian (textarea) */}
                {detailMode === 'rincian' && (
                  <textarea
                    value={deskripsi} onChange={(e) => setDeskripsi(e.target.value)}
                    placeholder="Tulis detail bebas, mis. &quot;Ayam geprek level 3, es teh, bungkus 2&quot;"
                    rows={3}
                    style={{
                      border: `1px solid ${COLORS.line}`, background: COLORS.bg,
                      borderRadius: 10, padding: '10px 12px',
                      fontSize: 13, color: COLORS.ink, outline: 'none',
                      fontFamily: 'inherit', resize: 'none',
                      animation: 'zash-fade-in .2s ease',
                    }}/>
                )}

                {/* Tabel (rows) */}
                {detailMode === 'tabel' && (
                  <div style={{ animation: 'zash-fade-in .2s ease' }}>
                    {/* Header kolom */}
                    <div style={{
                      display: 'flex', gap: 8,
                      fontSize: 9, fontWeight: 800, letterSpacing: 0.5,
                      color: COLORS.inkMute, padding: '0 2px 6px',
                    }}>
                      <div style={{ flex: 1.5 }}>KETERANGAN</div>
                      <div style={{ flex: 1, textAlign: 'right' }}>NOMINAL</div>
                      <div style={{ width: 26 }}/>
                    </div>

                    {/* Rows */}
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                      {tabelRows.map((row, i) => (
                        <div key={row.id} style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                          <input
                            value={row.ket}
                            onChange={(e) => updateRow(row.id, 'ket', e.target.value)}
                            placeholder={i === 0 ? 'Mis. Nasi padang' : 'Item lain'}
                            style={{
                              flex: 1.5, minWidth: 0,
                              border: `1px solid ${COLORS.line}`, background: COLORS.bg,
                              borderRadius: 9, padding: '9px 10px',
                              fontSize: 12, color: COLORS.ink, outline: 'none',
                              fontFamily: 'inherit',
                            }}/>
                          <div style={{ flex: 1, position: 'relative', minWidth: 0 }}>
                            <span style={{
                              position: 'absolute', left: 10, top: '50%', transform: 'translateY(-50%)',
                              fontSize: 11, color: COLORS.inkMute, fontWeight: 600,
                              pointerEvents: 'none',
                            }}>Rp</span>
                            <input
                              value={row.nom ? Number(row.nom).toLocaleString('id-ID') : ''}
                              onChange={(e) => updateRow(row.id, 'nom', e.target.value.replace(/\D/g, ''))}
                              placeholder="0"
                              inputMode="numeric"
                              style={{
                                width: '100%', boxSizing: 'border-box',
                                border: `1px solid ${COLORS.line}`, background: COLORS.bg,
                                borderRadius: 9, padding: '9px 10px 9px 30px',
                                fontSize: 12, color: COLORS.ink, outline: 'none',
                                fontFamily: 'inherit', textAlign: 'right',
                                fontWeight: 600,
                              }}/>
                          </div>
                          <button
                            onClick={() => removeRow(row.id)}
                            disabled={tabelRows.length <= 1}
                            style={{
                              width: 26, height: 26, borderRadius: 8,
                              appearance: 'none', cursor: tabelRows.length <= 1 ? 'not-allowed' : 'pointer',
                              background: 'transparent',
                              color: tabelRows.length <= 1 ? COLORS.line : '#C44',
                              border: 'none', fontSize: 18, lineHeight: 1, padding: 0,
                              fontFamily: 'inherit', flexShrink: 0,
                            }}>×</button>
                        </div>
                      ))}
                    </div>

                    {/* Tambah baris */}
                    <button onClick={addRow} style={{
                      appearance: 'none', cursor: 'pointer',
                      background: 'transparent', color: COLORS.navy,
                      border: `1px dashed ${COLORS.navy}55`,
                      borderRadius: 9, padding: '8px 12px',
                      fontSize: 12, fontWeight: 700,
                      width: '100%', marginTop: 8,
                      fontFamily: 'inherit',
                      display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6,
                    }}>
                      <Icon.plus/> Tambah baris
                    </button>

                    {/* Total */}
                    {totalTabel > 0 && (
                      <div style={{
                        display: 'flex', justifyContent: 'space-between', alignItems: 'baseline',
                        padding: '10px 2px 0', marginTop: 10,
                        borderTop: `1px dashed ${COLORS.line}`,
                      }}>
                        <span style={{ fontSize: 11, color: COLORS.inkSoft, fontWeight: 700, letterSpacing: 0.3 }}>TOTAL PERKIRAAN</span>
                        <span style={{ fontSize: 15, fontWeight: 800, color: COLORS.navy }}>{formatRp(totalTabel)}</span>
                      </div>
                    )}
                  </div>
                )}
              </div>
            </div>
          </div>
          )}

          {/* Divider antara Detail dan Lokasi — hanya saat tidak compact */}
          {!compactHeader && (
            <div style={{ height: 1, background: COLORS.line, margin: '0 16px' }}/>
          )}

          {/* Lokasi tujuan */}
          <div style={{ padding: '14px 16px 16px' }}>
            <div style={{
              fontSize: 12, fontWeight: 700, color: COLORS.ink,
              display: 'flex', alignItems: 'baseline', gap: 6, marginBottom: 10,
            }}>
              Lokasi tujuan
              <span style={{ fontSize: 11, color: COLORS.inkMute, fontWeight: 500 }}>· pilih salah satu</span>
            </div>
            <TujuanPicker
              value={tujuan}
              onChange={handleTujuan}
              alamatTersimpan="Rumah — Jl. Soekarno Hatta, Jember"
              estimasi={{ jarak: '2,4 km', waktu: '± 9 mnt' }}
              showEstimasi={tweaks.showEstimasi}
            />
          </div>
        </Card>

        {/* ─── BOX 2: Harga Tawaran (muncul setelah Box 1 terisi) ─────── */}
        {box1Filled && (
          <div style={{ animation: 'zash-step-in .35s cubic-bezier(.2,.7,.2,1) both' }}>
            <div style={{
              display: 'flex', alignItems: 'center', gap: 10, marginBottom: 8,
              padding: '0 4px',
            }}>
              <div style={{
                width: 26, height: 26, borderRadius: '50%',
                background: COLORS.gold, color: COLORS.navyDark,
                display: 'flex', alignItems: 'center', justifyContent: 'center',
                fontSize: 11, fontWeight: 800,
              }}>2</div>
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 14, fontWeight: 700, color: COLORS.ink }}>Harga Tawaran</div>
                <div style={{ fontSize: 11, color: COLORS.inkMute, marginTop: 1 }}>
                  Min. {formatRp(minimum)} · kelipatan {formatRp(step)}
                </div>
              </div>
            </div>
            <HargaCard
              harga={harga} minimum={minimum} step={step}
              onPlus={onPlus} onMinus={onMinus}
              quickChips={tweaks.quickChips} onChip={onChip}
            />
          </div>
        )}
      </div>

      {/* Sticky "Cari Mitra" — muncul setelah box 1 terisi */}
      {box1Filled && (
        <div style={{
          position: 'sticky', bottom: 0, left: 0, right: 0,
          padding: '14px 16px 28px',
          background: `linear-gradient(180deg, ${COLORS.bg}00, ${COLORS.bg} 35%)`,
          animation: 'zash-step-in .35s cubic-bezier(.2,.7,.2,1) both',
          marginTop: 8,
        }}>
          <StepCTA variant="gold" onClick={() => setSearching(true)}>
            <Icon.search/> Cari Mitra
          </StepCTA>
        </div>
      )}
    </div>
  );
}

Object.assign(window, { OrderBiddingScreen, COLORS, Icon, formatRp });
