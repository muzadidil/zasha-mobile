// Bidding Screen — realtime tawar-menawar dengan mitra
// Muncul setelah tap "Cari Mitra" di OrderBiddingScreen.
// State machine: 'searching' → 'bidding' → 'matched' | 'cancelled'

const MITRA_POOL = [
  { id: 'andi', nama: 'Andi Pratama', rating: 4.9, trips: 1240, kendaraan: 'Honda Beat 2022', plat: 'P 4271 KZ', warna: '#1F8A5B', eta: 4, jarakKe: '1,2 km', hargaDelta: 0 },
  { id: 'siti', nama: 'Siti Rahmawati', rating: 4.7, trips: 580, kendaraan: 'Yamaha Mio M3', plat: 'P 5614 PQ', warna: '#D45D9C', eta: 7, jarakKe: '2,0 km', hargaDelta: 5000 },
  { id: 'joko', nama: 'Joko Susanto', rating: 4.8, trips: 920, kendaraan: 'Honda Vario 125', plat: 'P 8132 ST', warna: '#2A6FDB', eta: 9, jarakKe: '2,6 km', hargaDelta: 0 },
  { id: 'bambang', nama: 'Bambang Tirto', rating: 4.6, trips: 320, kendaraan: 'Honda Scoopy', plat: 'P 2389 XY', warna: '#C9A227', eta: 12, jarakKe: '3,4 km', hargaDelta: 10000 },
];

// ── helpers ──────────────────────────────────────────────────────────────
const Star = ({ size = 12 }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor">
    <path d="M12 2l3.09 6.26L22 9.27l-5 4.87L18.18 22 12 18.56 5.82 22 7 14.14 2 9.27l6.91-1.01L12 2z"/>
  </svg>
);

const Avatar = ({ initial, color, size = 48 }) => (
  <div style={{
    width: size, height: size, borderRadius: '50%',
    background: `linear-gradient(135deg, ${color}, ${color}dd)`,
    color: '#fff',
    display: 'flex', alignItems: 'center', justifyContent: 'center',
    fontSize: size * 0.42, fontWeight: 800, flexShrink: 0,
    boxShadow: `0 4px 10px ${color}44`,
    fontFamily: 'inherit',
  }}>{initial}</div>
);

// ── Top bar untuk bidding ────────────────────────────────────────────────
function BiddingHeader({ phase, waitSeconds, offersCount, onCancel }) {
  const mm = String(Math.floor(waitSeconds / 60)).padStart(2, '0');
  const ss = String(waitSeconds % 60).padStart(2, '0');
  return (
    <div style={{
      position: 'relative',
      background: `linear-gradient(160deg, ${COLORS.navy} 0%, ${COLORS.navyDark} 100%)`,
      color: COLORS.white,
      padding: '58px 20px 20px',
      overflow: 'hidden',
    }}>
      {/* subtle radar background */}
      <div style={{
        position: 'absolute', right: -40, top: 0, width: 200, height: 200,
        opacity: 0.12, pointerEvents: 'none',
      }}>
        {[0, 1, 2].map(i => (
          <div key={i} style={{
            position: 'absolute', inset: 0, borderRadius: '50%',
            border: '2px solid #fff',
            animation: 'zash-pulse 2.4s ease-out infinite',
            animationDelay: `${i * 0.8}s`,
          }}/>
        ))}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
        <button onClick={onCancel} style={{
          appearance: 'none', border: 'none',
          background: 'rgba(255,255,255,0.12)',
          backdropFilter: 'blur(8px)', WebkitBackdropFilter: 'blur(8px)',
          width: 38, height: 38, borderRadius: 12,
          color: COLORS.white,
          display: 'flex', alignItems: 'center', justifyContent: 'center',
          cursor: 'pointer', flexShrink: 0,
        }}><Icon.back/></button>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 17, fontWeight: 700, lineHeight: 1.2 }}>
            {phase === 'searching' && 'Mencari mitra…'}
            {phase === 'bidding' && `${offersCount} mitra menawarkan`}
          </div>
          <div style={{
            fontSize: 12, opacity: 0.75, marginTop: 3,
            display: 'flex', alignItems: 'center', gap: 6,
          }}>
            <Icon.clock/>
            <span>Menunggu {mm}:{ss}</span>
            {phase === 'bidding' && (
              <span style={{
                marginLeft: 4, padding: '1px 6px',
                background: 'rgba(255,255,255,0.15)', borderRadius: 4,
                fontSize: 10, fontWeight: 700, letterSpacing: 0.3,
              }}>LIVE</span>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}

// ── Trip summary mini-card di atas (TANPA harga — harga ada di bawah) ───
function TripSummary({ kategoriEmoji, kategoriNama, tujuanLabel }) {
  return (
    <div style={{
      margin: '12px 16px 0',
      background: COLORS.white,
      borderRadius: 16,
      border: `1px solid ${COLORS.line}`,
      padding: '12px 14px',
      display: 'flex', alignItems: 'center', gap: 12,
    }}>
      <div style={{
        width: 40, height: 40, borderRadius: 12,
        background: '#FFF6DA',
        display: 'flex', alignItems: 'center', justifyContent: 'center',
        fontSize: 22,
      }}>{kategoriEmoji}</div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 13, fontWeight: 700, color: COLORS.ink }}>{kategoriNama}</div>
        <div style={{
          fontSize: 11, color: COLORS.inkMute, marginTop: 2,
          display: 'flex', alignItems: 'center', gap: 4,
          whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis',
        }}>
          <Icon.pin/> {tujuanLabel}
        </div>
      </div>
    </div>
  );
}

// ── Empty state saat searching (sebelum offer pertama) ───────────────────
function SearchingState({ customerBid }) {
  return (
    <div style={{
      padding: '40px 24px',
      display: 'flex', flexDirection: 'column', alignItems: 'center',
      animation: 'zash-step-in .35s ease both',
    }}>
      <div style={{ position: 'relative', width: 120, height: 120, marginBottom: 18 }}>
        {[0, 1, 2].map(i => (
          <div key={i} style={{
            position: 'absolute', inset: 0, borderRadius: '50%',
            border: `2px solid ${COLORS.navy}`,
            animation: 'zash-pulse 2s ease-out infinite',
            animationDelay: `${i * 0.6}s`,
            opacity: 0.45,
          }}/>
        ))}
        <div style={{
          position: 'absolute', inset: 30, borderRadius: '50%',
          background: `linear-gradient(135deg, ${COLORS.navy}, ${COLORS.navyDark})`,
          color: COLORS.gold,
          display: 'flex', alignItems: 'center', justifyContent: 'center',
          boxShadow: `0 8px 20px rgba(31,47,101,0.35)`,
        }}><Icon.radar/></div>
      </div>
      <div style={{ fontSize: 15, fontWeight: 700, color: COLORS.ink }}>Menyebar ke mitra terdekat…</div>
      <div style={{
        fontSize: 12, color: COLORS.inkSoft, marginTop: 6, textAlign: 'center',
        lineHeight: 1.5, maxWidth: 280,
      }}>
        Mitra di area kamu sedang melihat tawaran <strong style={{ color: COLORS.navy }}>{formatRp(customerBid)}</strong>.
        Sebentar lagi ada yang merespon.
      </div>
    </div>
  );
}

// ── Kartu tawaran mitra ──────────────────────────────────────────────────
function OfferCard({ offer, customerBid, onAccept, onTolak, isNew }) {
  const delta = offer.harga - customerBid;
  const sama = delta === 0;
  const lebih = delta > 0;

  return (
    <div style={{
      background: COLORS.white,
      borderRadius: 18,
      border: `1px solid ${COLORS.line}`,
      boxShadow: isNew
        ? `0 0 0 3px ${COLORS.gold}33, 0 6px 18px rgba(23,37,72,0.08)`
        : '0 1px 2px rgba(23,37,72,0.04), 0 6px 14px rgba(23,37,72,0.05)',
      padding: 14,
      animation: 'zash-offer-in .45s cubic-bezier(.2,.7,.2,1) both',
      position: 'relative',
      transition: 'box-shadow .4s',
    }}>
      {isNew && (
        <div style={{
          position: 'absolute', top: -8, right: 14,
          background: COLORS.gold, color: COLORS.navyDark,
          fontSize: 9, fontWeight: 800, letterSpacing: 0.5,
          padding: '3px 8px', borderRadius: 4,
          boxShadow: `0 2px 6px ${COLORS.gold}66`,
        }}>BARU</div>
      )}

      <div style={{ display: 'flex', gap: 12, alignItems: 'flex-start' }}>
        <Avatar initial={offer.nama.charAt(0)} color={offer.warna}/>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <span style={{ fontSize: 14, fontWeight: 700, color: COLORS.ink }}>{offer.nama}</span>
            <span style={{
              display: 'inline-flex', alignItems: 'center', gap: 2,
              fontSize: 11, fontWeight: 700, color: '#D9A400',
            }}>
              <Star/> {offer.rating.toFixed(1)}
            </span>
            <span style={{ fontSize: 10, color: COLORS.inkMute, marginLeft: 'auto' }}>
              {offer.trips} trip
            </span>
          </div>
          <div style={{
            fontSize: 11, color: COLORS.inkSoft, marginTop: 2,
            display: 'flex', alignItems: 'center', gap: 8,
            flexWrap: 'wrap',
          }}>
            <span>{offer.kendaraan}</span>
            <span style={{
              fontSize: 9, fontWeight: 700, letterSpacing: 0.5,
              background: COLORS.bg, color: COLORS.inkSoft,
              padding: '2px 5px', borderRadius: 3,
            }}>{offer.plat}</span>
          </div>
          <div style={{
            fontSize: 11, color: COLORS.inkMute, marginTop: 6,
            display: 'flex', gap: 10,
          }}>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3 }}>
              <Icon.clock/> {offer.eta} mnt
            </span>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3 }}>
              <Icon.route/> {offer.jarakKe}
            </span>
          </div>
        </div>
      </div>

      {/* Harga + delta */}
      <div style={{
        marginTop: 12, padding: '10px 12px',
        background: sama ? '#EAFBF1' : lebih ? '#FFF8E2' : COLORS.bg,
        borderRadius: 12,
        display: 'flex', alignItems: 'center', justifyContent: 'space-between',
        gap: 10,
      }}>
        <div>
          <div style={{
            fontSize: 9, fontWeight: 800, letterSpacing: 0.5,
            color: sama ? '#1F8A5B' : lebih ? '#A07700' : COLORS.inkSoft,
          }}>
            {sama ? 'SAMA DENGAN TAWARANMU' : lebih ? `+ ${formatRp(delta)} DARI TAWARANMU` : `- ${formatRp(-delta)}`}
          </div>
          <div style={{ fontSize: 18, fontWeight: 800, color: COLORS.ink, marginTop: 1 }}>
            {formatRp(offer.harga)}
          </div>
        </div>
        <div style={{ display: 'flex', gap: 6 }}>
          <button onClick={() => onTolak(offer.id)} style={{
            appearance: 'none', border: `1px solid ${COLORS.line}`,
            background: COLORS.white, color: COLORS.inkSoft,
            padding: '9px 12px', borderRadius: 10,
            fontSize: 12, fontWeight: 700, cursor: 'pointer',
            fontFamily: 'inherit',
          }}>Tolak</button>
          <button onClick={() => onAccept(offer)} style={{
            appearance: 'none', border: 'none',
            background: sama
              ? `linear-gradient(135deg, ${COLORS.goldLight} 0%, ${COLORS.gold} 100%)`
              : COLORS.navy,
            color: sama ? COLORS.navyDark : COLORS.white,
            padding: '9px 16px', borderRadius: 10,
            fontSize: 12, fontWeight: 800, cursor: 'pointer',
            fontFamily: 'inherit',
            boxShadow: sama
              ? '0 4px 10px rgba(201,162,39,0.4)'
              : '0 4px 10px rgba(31,47,101,0.3)',
          }}>Terima</button>
        </div>
      </div>
    </div>
  );
}

// ── Matched screen (setelah accept) ──────────────────────────────────────
function MatchedView({ mitra, harga, onSelesai }) {
  return (
    <div style={{
      background: COLORS.bg, minHeight: '100%',
      display: 'flex', flexDirection: 'column',
      animation: 'zash-step-in .4s ease both',
    }}>
      {/* Hero: success */}
      <div style={{
        background: `linear-gradient(160deg, ${COLORS.navy} 0%, ${COLORS.navyDark} 100%)`,
        color: COLORS.white, padding: '64px 24px 32px',
        textAlign: 'center', position: 'relative', overflow: 'hidden',
        borderBottomLeftRadius: 28, borderBottomRightRadius: 28,
      }}>
        <div style={{
          width: 72, height: 72, borderRadius: '50%',
          background: COLORS.gold, color: COLORS.navyDark,
          display: 'flex', alignItems: 'center', justifyContent: 'center',
          margin: '0 auto 14px',
          boxShadow: `0 8px 20px ${COLORS.gold}66`,
          animation: 'zash-pop-in .5s cubic-bezier(.2,1.4,.4,1) both',
        }}>
          <svg width="36" height="36" viewBox="0 0 24 24" fill="none">
            <path d="M5 12l5 5L20 7" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round"/>
          </svg>
        </div>
        <div style={{ fontSize: 20, fontWeight: 800 }}>Mitra ditemukan!</div>
        <div style={{ fontSize: 12, opacity: 0.75, marginTop: 4 }}>Mitra sedang menuju ke kamu</div>
      </div>

      {/* Driver card */}
      <div style={{ padding: 16 }}>
        <div style={{
          background: COLORS.white, borderRadius: 18,
          border: `1px solid ${COLORS.line}`,
          padding: 16,
          boxShadow: '0 8px 20px rgba(23,37,72,0.06)',
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
            <Avatar initial={mitra.nama.charAt(0)} color={mitra.warna} size={56}/>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 16, fontWeight: 800, color: COLORS.ink }}>{mitra.nama}</div>
              <div style={{
                fontSize: 12, color: COLORS.inkSoft, marginTop: 2,
                display: 'flex', alignItems: 'center', gap: 8,
              }}>
                <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3, color: '#D9A400', fontWeight: 700 }}>
                  <Star/> {mitra.rating.toFixed(1)}
                </span>
                <span>·</span>
                <span>{mitra.trips} trip</span>
              </div>
              <div style={{ fontSize: 12, color: COLORS.inkSoft, marginTop: 6 }}>
                {mitra.kendaraan} · <strong style={{ color: COLORS.ink }}>{mitra.plat}</strong>
              </div>
            </div>
          </div>

          <div style={{
            marginTop: 14, padding: '12px 14px',
            background: COLORS.bg, borderRadius: 12,
            display: 'flex', justifyContent: 'space-between', alignItems: 'center',
          }}>
            <div>
              <div style={{ fontSize: 10, color: COLORS.inkMute, fontWeight: 700, letterSpacing: 0.4 }}>HARGA DEAL</div>
              <div style={{ fontSize: 20, fontWeight: 800, color: COLORS.navy, marginTop: 1 }}>{formatRp(harga)}</div>
            </div>
            <div style={{ textAlign: 'right' }}>
              <div style={{ fontSize: 10, color: COLORS.inkMute, fontWeight: 700, letterSpacing: 0.4 }}>SAMPAI</div>
              <div style={{ fontSize: 14, fontWeight: 700, color: COLORS.ink, marginTop: 1 }}>± {mitra.eta} menit</div>
            </div>
          </div>

          {/* Chat / Telepon */}
          <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
            <button style={{
              flex: 1, appearance: 'none', cursor: 'pointer',
              background: COLORS.bg, color: COLORS.navy,
              border: `1px solid ${COLORS.line}`,
              padding: '12px', borderRadius: 12,
              fontSize: 13, fontWeight: 700,
              display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6,
              fontFamily: 'inherit',
            }}>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
                <path d="M21 12a9 9 0 11-3.5-7.1L21 3v6h-6" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" fill="none"/>
                <path d="M3 21l2-5h6a2 2 0 002-2v-3" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" fill="none"/>
              </svg>
              Chat
            </button>
            <button style={{
              flex: 1, appearance: 'none', cursor: 'pointer',
              background: COLORS.navy, color: COLORS.white,
              border: 'none',
              padding: '12px', borderRadius: 12,
              fontSize: 13, fontWeight: 700,
              display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6,
              fontFamily: 'inherit',
            }}>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
                <path d="M5 4a1 1 0 011-1h3l2 5-2.5 1.5a11 11 0 005 5L14 12l5 2v3a1 1 0 01-1 1A15 15 0 015 4z" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" fill="none"/>
              </svg>
              Telepon
            </button>
          </div>
        </div>

        <button onClick={onSelesai} style={{
          width: '100%', marginTop: 14,
          appearance: 'none', cursor: 'pointer',
          background: 'transparent', color: '#C44',
          border: `1px solid #C4444433`,
          padding: '12px', borderRadius: 12,
          fontSize: 13, fontWeight: 700,
          fontFamily: 'inherit',
        }}>Batalkan pesanan</button>
      </div>
    </div>
  );
}

// ── Compact persistent harga card (di bidding screen) ───────────────────
function PersistentHargaBox({ harga, minimum, step, onPlus, onMinus, quickChips, onChip }) {
  const atMin = harga <= minimum;
  return (
    <div style={{
      borderRadius: 18, padding: '14px 16px',
      background: `linear-gradient(150deg, ${COLORS.navy} 0%, ${COLORS.navyDark} 100%)`,
      color: COLORS.white,
      position: 'relative', overflow: 'hidden',
      boxShadow: '0 10px 24px rgba(23,37,72,0.25)',
    }}>
      <div style={{
        position: 'absolute', right: -40, bottom: -40, width: 120, height: 120,
        borderRadius: '50%',
        background: `radial-gradient(circle, ${COLORS.gold}33 0%, transparent 70%)`,
      }}/>
      <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 12 }}>
        <button onClick={onMinus} disabled={atMin} style={{
          appearance: 'none', border: 'none', cursor: atMin ? 'not-allowed' : 'pointer',
          width: 40, height: 40, borderRadius: '50%',
          background: atMin ? 'rgba(255,255,255,0.08)' : 'rgba(255,255,255,0.18)',
          color: atMin ? 'rgba(255,255,255,0.3)' : COLORS.white,
          display: 'flex', alignItems: 'center', justifyContent: 'center',
          flexShrink: 0,
          border: `1px solid ${atMin ? 'transparent' : 'rgba(255,255,255,0.25)'}`,
        }}>
          <Icon.minus/>
        </button>

        <div style={{ flex: 1, textAlign: 'center' }}>
          <div style={{
            fontSize: 9, fontWeight: 800, letterSpacing: 0.5,
            opacity: 0.65,
          }}>TAWARANMU SEKARANG</div>
          <div key={harga} style={{
            fontSize: 22, fontWeight: 800, letterSpacing: -0.3, marginTop: 2,
            animation: 'zash-fade-in .2s ease',
          }}>{formatRp(harga)}</div>
        </div>

        <button onClick={onPlus} style={{
          appearance: 'none', border: 'none', cursor: 'pointer',
          width: 40, height: 40, borderRadius: '50%',
          background: COLORS.gold, color: COLORS.navyDark,
          display: 'flex', alignItems: 'center', justifyContent: 'center',
          boxShadow: '0 4px 10px rgba(201,162,39,0.45)',
          flexShrink: 0,
        }}>
          <Icon.plus/>
        </button>
      </div>

      {quickChips && (
        <div style={{
          display: 'flex', gap: 6, marginTop: 10, justifyContent: 'center',
        }}>
          {[5000, 10000, 25000].map(v => (
            <button key={v} onClick={() => onChip(v)} style={{
              appearance: 'none', cursor: 'pointer',
              background: 'rgba(255,255,255,0.1)',
              color: COLORS.white,
              border: '1px solid rgba(255,255,255,0.2)',
              padding: '5px 10px', borderRadius: 999,
              fontSize: 10, fontWeight: 700,
              fontFamily: 'inherit',
            }}>+ Rp {v/1000}k</button>
          ))}
        </div>
      )}

      <div style={{
        marginTop: 8, fontSize: 10, opacity: 0.7, textAlign: 'center',
      }}>Naikkan tawaran kalau mitra lama merespon</div>
    </div>
  );
}

// ── Main BiddingScreen container ─────────────────────────────────────────
function BiddingScreen({
  kategoriEmoji, kategoriNama, tujuanLabel,
  customerBid, minimum, step,
  onPlus, onMinus, onChip, quickChips,
  onCancel,
}) {
  const [phase, setPhase] = React.useState('searching'); // searching | bidding | matched
  const [offers, setOffers] = React.useState([]);
  const [waitSeconds, setWaitSeconds] = React.useState(0);
  const [matchedMitra, setMatchedMitra] = React.useState(null);
  const [newOfferId, setNewOfferId] = React.useState(null);

  // Simulate realtime: mitra responses staggered
  React.useEffect(() => {
    const timers = [];
    timers.push(setTimeout(() => setPhase('bidding'), 1400));

    MITRA_POOL.slice(0, 4).forEach((m, i) => {
      timers.push(setTimeout(() => {
        const offer = { ...m, harga: customerBid + m.hargaDelta };
        setOffers(prev => [...prev, offer]);
        setNewOfferId(offer.id);
        // Clear "BARU" badge after 3s
        const clearT = setTimeout(() => setNewOfferId(id => id === offer.id ? null : id), 2800);
        timers.push(clearT);
      }, 1800 + i * 1900));
    });

    const tick = setInterval(() => setWaitSeconds(s => s + 1), 1000);
    return () => { timers.forEach(clearTimeout); clearInterval(tick); };
  }, [customerBid]);

  const onAccept = (offer) => {
    setMatchedMitra(offer);
    setPhase('matched');
  };
  const onTolak = (id) => {
    setOffers(prev => prev.filter(o => o.id !== id));
  };

  if (phase === 'matched') {
    return <MatchedView mitra={matchedMitra} harga={matchedMitra.harga} onSelesai={onCancel}/>;
  }

  return (
    <div style={{
      background: COLORS.bg, minHeight: '100%',
      display: 'flex', flexDirection: 'column',
    }}>
      <BiddingHeader
        phase={phase}
        waitSeconds={waitSeconds}
        offersCount={offers.length}
        onCancel={onCancel}
      />
      <TripSummary
        kategoriEmoji={kategoriEmoji}
        kategoriNama={kategoriNama}
        tujuanLabel={tujuanLabel}
      />

      {phase === 'searching' && offers.length === 0 && (
        <SearchingState customerBid={customerBid}/>
      )}

      {offers.length > 0 && (
        <div style={{ padding: '18px 16px 0' }}>
          <div style={{
            fontSize: 11, fontWeight: 800, letterSpacing: 0.5,
            color: COLORS.inkMute, marginBottom: 10,
            display: 'flex', alignItems: 'center', gap: 6,
          }}>
            TAWARAN MASUK
            <span style={{
              background: COLORS.navy, color: COLORS.white,
              padding: '1px 7px', borderRadius: 999,
              fontSize: 10, fontWeight: 700, letterSpacing: 0,
            }}>{offers.length}</span>
            <span style={{
              marginLeft: 'auto',
              fontSize: 10, fontWeight: 600, color: COLORS.inkMute,
              letterSpacing: 0,
              display: 'inline-flex', alignItems: 'center', gap: 4,
            }}>
              <span style={{
                width: 6, height: 6, borderRadius: '50%',
                background: '#1F8A5B',
                animation: 'zash-blink 1.4s ease-in-out infinite',
              }}/>
              realtime
            </span>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {offers
              .sort((a, b) => a.harga - b.harga) // urutkan termurah dulu
              .map(offer => (
                <OfferCard
                  key={offer.id}
                  offer={offer}
                  customerBid={customerBid}
                  isNew={newOfferId === offer.id}
                  onAccept={onAccept}
                  onTolak={onTolak}
                />
              ))}
          </div>
        </div>
      )}

      {/* Sticky bottom: persistent harga box + cancel link */}
      <div style={{
        position: 'sticky', bottom: 0, left: 0, right: 0,
        padding: '14px 16px 24px',
        background: `linear-gradient(180deg, ${COLORS.bg}00, ${COLORS.bg} 25%)`,
        marginTop: 'auto',
        display: 'flex', flexDirection: 'column', gap: 10,
      }}>
        <PersistentHargaBox
          harga={customerBid} minimum={minimum} step={step}
          onPlus={onPlus} onMinus={onMinus}
          quickChips={quickChips} onChip={onChip}
        />
        <button onClick={onCancel} style={{
          appearance: 'none', cursor: 'pointer',
          background: 'transparent', color: COLORS.inkSoft,
          border: 'none',
          padding: '4px', fontSize: 12, fontWeight: 600,
          fontFamily: 'inherit',
          textDecoration: 'underline', textUnderlineOffset: 3,
        }}>Batalkan pencarian</button>
      </div>
    </div>
  );
}

Object.assign(window, { BiddingScreen });
