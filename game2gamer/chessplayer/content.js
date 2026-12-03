(() => {
    if (window.__chessplayerMzmoInstalled) return;
  
    function isGamePageUrl() {
      const loc = window.location;
      if (loc.protocol !== 'https:' || loc.hostname !== 'lichess.org') return false;
      const segments = (loc.pathname || '').replace(/\/+$/, '').split('/').filter(Boolean);
      return segments.length >= 2 && segments[0] === 'game' && Boolean(segments[1]);
    }
  
    if (!isGamePageUrl()) return;
    window.__chessplayerMzmoInstalled = true;
  
    const STORAGE_KEY = 'chessplayer_mzmo_opp_history_v2';
    const WHITE = 'w';
    const BLACK = 'b';
    const PIECE_VALUES = { p: 100, n: 320, b: 330, r: 500, q: 900, k: 20000 };
    const FILES = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
    const UNICODE_PIECES = {
      wp: '\u2659', wn: '\u2658', wb: '\u2657', wr: '\u2656', wq: '\u2655', wk: '\u2654',
      bp: '\u265F', bn: '\u265E', bb: '\u265D', br: '\u265C', bq: '\u265B', bk: '\u265A'
    };
  
    function part1By1(n) {
      n &= 0x0000ffff;
      n = (n | (n << 8)) & 0x00ff00ff;
      n = (n | (n << 4)) & 0x0f0f0f0f;
      n = (n | (n << 2)) & 0x33333333;
      n = (n | (n << 1)) & 0x55555555;
      return n;
    }
  
    function morton2D(x, y) {
      return part1By1(x) | (part1By1(y) << 1);
    }
  
    function sqName(x, y) {
      return `${FILES[x]}${8 - y}`;
    }
  
    function inBounds(x, y) {
      return x >= 0 && x < 8 && y >= 0 && y < 8;
    }
  
    function cloneBoard(b) {
      return b.map((row) => row.map((cell) => (cell ? { ...cell } : null)));
    }
  
    function boardsEqual(a, b) {
      if (!a || !b) return false;
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const ca = a[y][x];
          const cb = b[y][x];
          if (!ca && !cb) continue;
          if (!ca || !cb || ca.color !== cb.color || ca.type !== cb.type) return false;
        }
      }
      return true;
    }
  
    const state = {
      collapsed: false,
      showBoard: true,
      showZOverlay: true,
      activeTab: 'guide', // 'guide' | 'log' | 'opp'
      gameId: getGameId(),
      oppName: 'Anonymous',
      oppKey: 'lichess:anonymous',
      lastRecordedOutcomeGameId: null,
      moveLog: [],
      castling: { wk: true, wq: true, bk: true, bq: true },
      lastBoardSnapshot: null,
      lastTurnColor: null,
      lastEvalMs: 0.18,
      predictedOppPlan: 'Central Presence & Rapid Mobilization',
      oppHistory: {
        games: 0,
        wins: 0,
        losses: 0,
        draws: 0,
        plans: {}
      },
      pollTimer: null
    };
  
    function getGameId() {
      const segs = (window.location.pathname || '').replace(/\/+$/, '').split('/').filter(Boolean);
      return segs[1] || 'unknown';
    }
  
    function sanitizeName(raw) {
      const cleaned = (raw || '').replace(/\s+/g, ' ').trim();
      if (!cleaned) return 'Anonymous';
      return cleaned.replace(/^(stockfish\s+level\s+\d+|anonymous|bot)\s*/i, (m) => m.trim()) || cleaned;
    }
  
    function loadOppHistory(oppKey, cb) {
      try {
        if (chrome && chrome.storage && chrome.storage.local) {
          chrome.storage.local.get([STORAGE_KEY], (res) => {
            const all = (res && res[STORAGE_KEY]) || {};
            const entry = all[oppKey];
            state.oppHistory = entry ? {
              games: entry.games || 0,
              wins: entry.wins || 0,
              losses: entry.losses || 0,
              draws: entry.draws || 0,
              plans: entry.plans || {}
            } : { games: 0, wins: 0, losses: 0, draws: 0, plans: {} };
            if (cb) cb();
          });
          return;
        }
      } catch (_) {}
      if (cb) cb();
    }
  
    function saveOppHistory() {
      try {
        if (chrome && chrome.storage && chrome.storage.local) {
          chrome.storage.local.get([STORAGE_KEY], (res) => {
            const all = (res && res[STORAGE_KEY]) || {};
            all[state.oppKey] = state.oppHistory;
            chrome.storage.local.set({ [STORAGE_KEY]: all });
          });
        }
      } catch (_) {}
    }
  
    function parseTransformXY(el) {
      let tx = 0;
      let ty = 0;
      const tr = el.style.transform || '';
      const mTranslate = tr.match(/translate3d\(([-0-9.]+)px,\s*([-0-9.]+)px(?:,\s*[-0-9.]+px)?\)|translate\(([-0-9.]+)px,\s*([-0-9.]+)px\)/);
      if (mTranslate) {
        tx = parseFloat(mTranslate[1] ?? mTranslate[3]);
        ty = parseFloat(mTranslate[2] ?? mTranslate[4]);
        return { tx, ty };
      }
      const computed = getComputedStyle(el).transform;
      if (computed && computed !== 'none') {
        const m = computed.match(/matrix3d\(([^)]+)\)|matrix\(([^)]+)\)/);
        if (m) {
          const parts = (m[1] || m[2]).split(',').map(Number);
          if (parts.length === 16) {
            tx = parts[12] || 0;
            ty = parts[13] || 0;
          } else if (parts.length === 6) {
            tx = parts[4] || 0;
            ty = parts[5] || 0;
          }
        }
      }
      return { tx, ty };
    }
  
    function extractOpponentInfo(myColor) {
      const oppColor = myColor === WHITE ? BLACK : WHITE;
      const oppNameEl =
        document.querySelector('.game__meta__players .player .user-link') ||
        document.querySelector('.game__meta__players .player span.name') ||
        document.querySelector('.rclock-top .user-link') ||
        document.querySelector('main .user-link');
      const rawName = oppNameEl ? oppNameEl.textContent : 'Anonymous';
      const oppName = sanitizeName(rawName);
      const oppKey = `lichess:${oppName.toLowerCase()}`;
      return { oppName, oppKey, oppColor };
    }
  
    function detectGameOutcome(myColor) {
      const statusEl =
        document.querySelector('.result-wrap .status') ||
        document.querySelector('.game-over .status') ||
        document.querySelector('.ruser-bottom + .result') ||
        document.querySelector('.result');
      const resultEl =
        document.querySelector('.result-wrap .result') ||
        document.querySelector('.game-over .result');
  
      const combined = `${statusEl ? statusEl.textContent : ''} ${resultEl ? resultEl.textContent : ''}`.trim().toLowerCase();
      if (!combined) return null;
  
      if (combined.includes('draw') || combined.includes('stalemate') || combined.includes('1/2')) {
        return 'draw';
      }
      if (combined.includes('white is victorious') || combined.startsWith('1-0')) {
        return myColor === WHITE ? 'win' : 'loss';
      }
      if (combined.includes('black is victorious') || combined.startsWith('0-1')) {
        return myColor === BLACK ? 'win' : 'loss';
      }
      if (combined.includes('you won') || combined.includes('victory')) {
        return 'win';
      }
      if (combined.includes('you lost') || combined.includes('defeat')) {
        return 'loss';
      }
      return null;
    }
  
    function readLichessBoardState() {
      const cgWrap = document.querySelector('.cg-wrap');
      const boardEl = document.querySelector('cg-board');
      if (!cgWrap || !boardEl) return null;
  
      const rect = boardEl.getBoundingClientRect();
      if (!rect.width || !rect.height) return null;
  
      const sqSize = rect.width / 8;
      const isFlipped = cgWrap.classList.contains('orientation-black');
      const board = Array.from({ length: 8 }, () => Array(8).fill(null));
  
      const typeMap = {
        pawn: 'p',
        knight: 'n',
        bishop: 'b',
        rook: 'r',
        queen: 'q',
        king: 'k'
      };
  
      const pieces = boardEl.querySelectorAll('piece:not(.ghost)');
      for (const el of pieces) {
        const cls = el.className || '';
        const color = cls.includes('white') ? WHITE : cls.includes('black') ? BLACK : null;
        if (!color) continue;
  
        let pType = null;
        for (const [k, v] of Object.entries(typeMap)) {
          if (cls.includes(k)) {
            pType = v;
            break;
          }
        }
        if (!pType) continue;
  
        const { tx, ty } = parseTransformXY(el);
        const colIdx = Math.max(0, Math.min(7, Math.round(tx / sqSize)));
        const rowIdx = Math.max(0, Math.min(7, Math.round(ty / sqSize)));
  
        const boardX = isFlipped ? 7 - colIdx : colIdx;
        const boardY = isFlipped ? 7 - rowIdx : rowIdx;
        board[boardY][boardX] = { color, type: pType };
      }
  
      const myColor = isFlipped ? BLACK : WHITE;
      const oppInfo = extractOpponentInfo(myColor);
  
      const turnTextEl = document.querySelector('.rclock-turn__text');
      const turnText = (turnTextEl ? turnTextEl.textContent : '').trim().toLowerCase();
      const titleText = (document.title || '').toLowerCase();
  
      const moveEls = Array.from(document.querySelectorAll('.moves move, l4x kv'));
      const recordedSans = moveEls
        .map((el) => (el.textContent || '').trim())
        .filter((t) => t && !/^\d+\.?(\.\.\.)?$/.test(t) && !/^(1-0|0-1|1\/2-1\/2|\*)$/.test(t));
      const domPly = recordedSans.length;
      const plyCount = Math.max(domPly, state.moveLog.length);
      const parityTurn = plyCount % 2 === 0 ? WHITE : BLACK;
  
      const bottomClock = document.querySelector('.rclock-bottom');
      const topClock = document.querySelector('.rclock-top');
      const bottomActive = Boolean(
        bottomClock &&
        (bottomClock.classList.contains('rclock-turn') ||
          bottomClock.classList.contains('running') ||
          bottomClock.querySelector('.rclock-turn__text'))
      );
      const topActive = Boolean(
        topClock &&
        (topClock.classList.contains('rclock-turn') ||
          topClock.classList.contains('running') ||
          topClock.querySelector('.rclock-turn__text'))
      );
  
      let isYourTurn = false;
      if (turnText.includes('your turn') || titleText.startsWith('your turn')) {
        isYourTurn = true;
      } else if (bottomActive && !topActive) {
        isYourTurn = true;
      } else if (!bottomActive && topActive) {
        isYourTurn = false;
      } else if (cgWrap.classList.contains('manipulable')) {
        isYourTurn = parityTurn === myColor;
      }
  
      const activeSide = isYourTurn ? myColor : oppInfo.oppColor;
      const outcome = detectGameOutcome(myColor);
  
      return {
        board,
        myColor,
        oppColor: oppInfo.oppColor,
        oppName: oppInfo.oppName,
        oppKey: oppInfo.oppKey,
        activeSide,
        isYourTurn,
        plyCount,
        recordedSans,
        outcome
      };
    }
  
    function findKing(b, color) {
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const p = b[y][x];
          if (p && p.color === color && p.type === 'k') return { x, y };
        }
      }
      return null;
    }
  
    function isSquareAttacked(b, tx, ty, byColor) {
      const pawnDir = byColor === WHITE ? 1 : -1;
      for (const dx of [-1, 1]) {
        const px = tx + dx, py = ty + pawnDir;
        if (inBounds(px, py)) {
          const p = b[py][px];
          if (p && p.color === byColor && p.type === 'p') return true;
        }
      }
      const knightD = [[-2,-1],[-2,1],[-1,-2],[-1,2],[1,-2],[1,2],[2,-1],[2,1]];
      for (const [dx, dy] of knightD) {
        const nx = tx + dx, ny = ty + dy;
        if (inBounds(nx, ny)) {
          const p = b[ny][nx];
          if (p && p.color === byColor && p.type === 'n') return true;
        }
      }
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (dx === 0 && dy === 0) continue;
          const nx = tx + dx, ny = ty + dy;
          if (inBounds(nx, ny)) {
            const p = b[ny][nx];
            if (p && p.color === byColor && p.type === 'k') return true;
          }
        }
      }
      const ortho = [[1,0],[-1,0],[0,1],[0,-1]];
      for (const [dx, dy] of ortho) {
        let nx = tx + dx, ny = ty + dy;
        while (inBounds(nx, ny)) {
          const p = b[ny][nx];
          if (p) {
            if (p.color === byColor && (p.type === 'r' || p.type === 'q')) return true;
            break;
          }
          nx += dx; ny += dy;
        }
      }
      const diag = [[1,1],[1,-1],[-1,1],[-1,-1]];
      for (const [dx, dy] of diag) {
        let nx = tx + dx, ny = ty + dy;
        while (inBounds(nx, ny)) {
          const p = b[ny][nx];
          if (p) {
            if (p.color === byColor && (p.type === 'b' || p.type === 'q')) return true;
            break;
          }
          nx += dx; ny += dy;
        }
      }
      return false;
    }
  
    function isInCheck(b, color) {
      const k = findKing(b, color);
      if (!k) return true;
      const opp = color === WHITE ? BLACK : WHITE;
      return isSquareAttacked(b, k.x, k.y, opp);
    }
  
    // Count how many high-value enemy targets (Q, R, B, N, or K) a piece at (fx, fy) attacks
    // in position `b`, and return total threatened value + target count.
    function evaluateForkPotential(b, fx, fy, color) {
      const p = b[fy]?.[fx];
      if (!p || p.color !== color) return { targets: 0, value: 0 };
      const opp = color === WHITE ? BLACK : WHITE;
      const attackedTargets = [];
  
      if (p.type === 'p') {
        const dir = color === WHITE ? -1 : 1;
        for (const dx of [-1, 1]) {
          const nx = fx + dx, ny = fy + dir;
          if (inBounds(nx, ny)) {
            const t = b[ny][nx];
            if (t && t.color === opp && t.type !== 'p') attackedTargets.push(t);
          }
        }
      } else if (p.type === 'n') {
        const d = [[-2,-1],[-2,1],[-1,-2],[-1,2],[1,-2],[1,2],[2,-1],[2,1]];
        for (const [dx, dy] of d) {
          const nx = fx + dx, ny = fy + dy;
          if (inBounds(nx, ny)) {
            const t = b[ny][nx];
            if (t && t.color === opp && t.type !== 'p') attackedTargets.push(t);
          }
        }
      } else if (p.type === 'k') {
        for (let dy = -1; dy <= 1; dy++) {
          for (let dx = -1; dx <= 1; dx++) {
            if (dx === 0 && dy === 0) continue;
            const nx = fx + dx, ny = fy + dy;
            if (inBounds(nx, ny)) {
              const t = b[ny][nx];
              if (t && t.color === opp && t.type !== 'p') attackedTargets.push(t);
            }
          }
        }
      } else {
        const dirs = [];
        if (p.type === 'r' || p.type === 'q') dirs.push([1,0],[-1,0],[0,1],[0,-1]);
        if (p.type === 'b' || p.type === 'q') dirs.push([1,1],[1,-1],[-1,1],[-1,-1]);
        for (const [dx, dy] of dirs) {
          let nx = fx + dx, ny = fy + dy;
          while (inBounds(nx, ny)) {
            const t = b[ny][nx];
            if (t) {
              if (t.color === opp && t.type !== 'p') attackedTargets.push(t);
              break;
            }
            nx += dx; ny += dy;
          }
        }
      }
  
      if (attackedTargets.length < 2) return { targets: attackedTargets.length, value: 0 };
      const totalVal = attackedTargets.reduce((acc, t) => acc + (t.type === 'k' ? 600 : PIECE_VALUES[t.type]), 0);
      return { targets: attackedTargets.length, value: totalVal };
    }
  
    // Direct check: does a candidate move allow the opponent to capture our Queen
    // (e.g. via a knight jump, bishop/rook/queen/pawn capture) on their reply?
    function detectQueenThreatAfterMove(b, myColor, oppColor, castling) {
      let queenSq = null;
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const p = b[y][x];
          if (p && p.color === myColor && p.type === 'q') {
            queenSq = { x, y };
            break;
          }
        }
        if (queenSq) break;
      }
      if (!queenSq) return { canTakeQueen: false, penalty: 0, attackerType: null };
  
      const oppMoves = generateLegalMoves(b, oppColor, castling);
      let canTakeQueen = false;
      let attackerType = null;
  
      for (const om of oppMoves) {
        if (om.toX === queenSq.x && om.toY === queenSq.y) {
          canTakeQueen = true;
          attackerType = b[om.fromY]?.[om.fromX]?.type || null;
          break;
        }
      }
  
      if (!canTakeQueen) {
        // Also check if our Queen is attacked by an enemy knight/piece while undefended
        if (isSquareAttacked(b, queenSq.x, queenSq.y, oppColor) && !isSquareAttacked(b, queenSq.x, queenSq.y, myColor)) {
          return { canTakeQueen: false, penalty: 650, attackerType: null };
        }
        return { canTakeQueen: false, penalty: 0, attackerType: null };
      }
  
      const queenDefended = isSquareAttacked(b, queenSq.x, queenSq.y, myColor);
      const atkVal = attackerType ? PIECE_VALUES[attackerType] : 320;
      // Allowing a Knight (320) or any piece to take the Queen (900) is catastrophic
      const penalty = !queenDefended
        ? 920
        : Math.max(580, 900 - atkVal * 0.45);
  
      return { canTakeQueen: true, penalty: Math.round(penalty), attackerType };
    }
  
    // Detect if opponent has an immediate tactical fork threat against our high-value pieces
    function detectIncomingForkRisk(b, myColor, oppColor, castling) {
      const oppMoves = generateLegalMoves(b, oppColor, castling);
      let maxForkPenalty = 0;
      for (const om of oppMoves) {
        const fk = evaluateForkPotential(om.applied.board, om.toX, om.toY, oppColor);
        if (fk.targets >= 2) {
          const hitsHighValue =
            (om.applied.board[om.toY][om.toX]?.type !== 'p') || fk.value >= 650;
          if (hitsHighValue) {
            maxForkPenalty = Math.max(maxForkPenalty, Math.round(fk.value * 0.45));
          }
        }
      }
      return maxForkPenalty;
    }
  
    // Detect if a move is an uncompensated gambit (sacrificing material in the opening/early midgame
    // without immediate check, capture compensation, or strong core/king-ring initiative)
    function isUncompensatedGambit(m, color, plyCount) {
      const opp = color === WHITE ? BLACK : WHITE;
      const nb = m.applied.board;
      const movedPiece = nb[m.toY][m.toX];
      if (!movedPiece || movedPiece.type === 'k') return false;
  
      const destAttacked = isSquareAttacked(nb, m.toX, m.toY, opp);
      const destDefended = isSquareAttacked(nb, m.toX, m.toY, color);
      if (!destAttacked) return false;
  
      const capturedVal = m.captured ? PIECE_VALUES[m.captured.type] : 0;
      const movedVal = PIECE_VALUES[movedPiece.type];
      const netSacrifice = !destDefended ? movedVal - capturedVal : Math.max(0, movedVal - 120 - capturedVal);
  
      if (netSacrifice < 80) return false;
  
      const givesCheck = isInCheck(nb, opp);
      const inCore = m.toX >= 2 && m.toX <= 5 && m.toY >= 2 && m.toY <= 5;
      if (givesCheck) return false;
  
      // A gambit is only tolerated when sacrificing a pawn early for strong center control;
      // sacrificing pieces or sacrificing pawns without center compensation is an uncompensated gambit.
      if (movedPiece.type !== 'p') return true;
      if (plyCount > 22) return true;
      return !inCore;
    }
  
    // Check if a square (tx, ty) can be captured by an enemy pawn (`byColor`)
    function isAttackedByPawn(b, tx, ty, byColor) {
      const pawnDir = byColor === WHITE ? 1 : -1;
      for (const dx of [-1, 1]) {
        const px = tx + dx, py = ty + pawnDir;
        if (inBounds(px, py)) {
          const p = b[py][px];
          if (p && p.color === byColor && p.type === 'p') return true;
        }
      }
      return false;
    }
  
    // Evaluate vulnerability of friendly pieces (especially those in or integral to the center)
    // to being captured by an enemy pawn or left exposed after a candidate move.
    function evaluateCentralPawnCaptureRisk(b, color, oppColor) {
      let penalty = 0;
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const fp = b[y][x];
          if (!fp || fp.color !== color || fp.type === 'k' || fp.type === 'p') continue;
          if (!isAttackedByPawn(b, x, y, oppColor)) continue;
  
          const isCenterCore = x >= 2 && x <= 5 && y >= 2 && y <= 5;
          const isDeepCenter = x >= 3 && x <= 4 && y >= 3 && y <= 4;
          const defended = isSquareAttacked(b, x, y, color);
  
          // Any piece attacked by an enemy pawn is in immediate danger of being traded/lost to a pawn.
          // If it sits in or supports the center (c3-f6 / d4-e5), the structural cost is much higher.
          const centerMultiplier = isDeepCenter ? 1.65 : isCenterCore ? 1.35 : 1.0;
          const defenseFactor = defended ? 0.85 : 1.25;
          penalty += PIECE_VALUES[fp.type] * centerMultiplier * defenseFactor;
        }
      }
      return Math.round(penalty);
    }
  
    // Detect if the opponent just made an aggressive/attacking move on the previous ply
    // (e.g., a capture, check, or deep advance into our half) so opening tit-for-tat can respond safely.
    function detectOpponentAggression(prevBoard, currBoard, oppColor) {
      if (!prevBoard || !currBoard) return { aggressive: false, isCapture: false, isCheck: false };
      const isCheck = isInCheck(currBoard, oppColor === WHITE ? BLACK : WHITE);
      let lostOwnPiece = false;
      let deepOppPiece = false;
  
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const before = prevBoard[y][x];
          const after = currBoard[y][x];
          if (before && before.color !== oppColor && (!after || after.color === oppColor)) {
            lostOwnPiece = true;
          }
          if (after && after.color === oppColor && after.type !== 'p' && after.type !== 'k') {
            if ((oppColor === WHITE && y <= 3) || (oppColor === BLACK && y >= 4)) {
              deepOppPiece = true;
            }
          }
        }
      }
  
      return {
        aggressive: isCheck || lostOwnPiece || deepOppPiece,
        isCapture: lostOwnPiece,
        isCheck
      };
    }
  
    // Determine whether side `color` is forced to attack ("have to") vs preferring defense & safe trades.
    // Attacking is inherently riskier than defending, so we only attack when forced/compelled
    // (e.g., opponent is in check, opponent hangs high-value undefended material, or we are in check/under direct threat).
    function evaluateAttackNecessity(b, color, castling, plyCount, oppAggression) {
      const opp = color === WHITE ? BLACK : WHITE;
      const inCheckSelf = isInCheck(b, color);
      const givesCheckNow = isInCheck(b, opp);
      const oppMoves = generateLegalMoves(b, opp, castling);
  
      let hangingOppValue = 0;
      let threatenedOwnValue = 0;
      let directOppCaptures = 0;
  
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const p = b[y][x];
          if (!p || p.type === 'k') continue;
          if (p.color === opp && isSquareAttacked(b, x, y, color) && !isSquareAttacked(b, x, y, opp)) {
            hangingOppValue += PIECE_VALUES[p.type];
          }
          if (p.color === color && isSquareAttacked(b, x, y, opp) && !isSquareAttacked(b, x, y, color)) {
            threatenedOwnValue += PIECE_VALUES[p.type];
          }
        }
      }
  
      for (const om of oppMoves) {
        if (om.captured && PIECE_VALUES[om.captured.type] >= 300) {
          directOppCaptures += PIECE_VALUES[om.captured.type];
        }
      }
  
      const metricsNow = computeBoardMetrics(b, color, opp);
      const materialBehind = (metricsNow.oMat - metricsNow.fMat) >= 2;
      const inOpeningTitForTat = plyCount < 8 && !materialBehind;
      const mustAttack =
        givesCheckNow ||
        hangingOppValue >= 320 ||
        materialBehind ||
        (!inOpeningTitForTat && plyCount >= 8 && (threatenedOwnValue >= 200 || directOppCaptures >= 200));
  
      return {
        inOpeningTitForTat,
        mustAttack,
        inCheckSelf,
        threatenedOwnValue,
        hangingOppValue,
        oppAggression
      };
    }
  
    function applyMoveRaw(b, move, castling) {
      const nb = cloneBoard(b);
      const nc = { ...castling };
      const piece = nb[move.fromY][move.fromX];
      nb[move.fromY][move.fromX] = null;
  
      if (piece.type === 'k' && Math.abs(move.toX - move.fromX) === 2) {
        if (move.toX === 6) {
          nb[move.fromY][5] = nb[move.fromY][7];
          nb[move.fromY][7] = null;
        } else if (move.toX === 2) {
          nb[move.fromY][3] = nb[move.fromY][0];
          nb[move.fromY][0] = null;
        }
      }
  
      if (piece.type === 'p' && (move.toY === 0 || move.toY === 7)) {
        nb[move.toY][move.toX] = { color: piece.color, type: 'q' };
      } else {
        nb[move.toY][move.toX] = piece;
      }
  
      if (piece.type === 'k') {
        if (piece.color === WHITE) { nc.wk = false; nc.wq = false; }
        else { nc.bk = false; nc.bq = false; }
      }
      if (move.fromX === 0 && move.fromY === 7) nc.wq = false;
      if (move.fromX === 7 && move.fromY === 7) nc.wk = false;
      if (move.fromX === 0 && move.fromY === 0) nc.bq = false;
      if (move.fromX === 7 && move.fromY === 0) nc.bk = false;
      if (move.toX === 0 && move.toY === 7) nc.wq = false;
      if (move.toX === 7 && move.toY === 7) nc.wk = false;
      if (move.toX === 0 && move.toY === 0) nc.bq = false;
      if (move.toX === 7 && move.toY === 0) nc.bk = false;
  
      return { board: nb, castling: nc };
    }
  
    function generateLegalMoves(b, color, castling) {
      const pseudo = [];
      const opp = color === WHITE ? BLACK : WHITE;
  
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const p = b[y][x];
          if (!p || p.color !== color) continue;
  
          if (p.type === 'p') {
            const dir = color === WHITE ? -1 : 1;
            const startY = color === WHITE ? 6 : 1;
            if (inBounds(x, y + dir) && !b[y + dir][x]) {
              pseudo.push({ fromX: x, fromY: y, toX: x, toY: y + dir, captured: null });
              if (y === startY && !b[y + dir * 2][x]) {
                pseudo.push({ fromX: x, fromY: y, toX: x, toY: y + dir * 2, captured: null });
              }
            }
            for (const dx of [-1, 1]) {
              const nx = x + dx, ny = y + dir;
              if (inBounds(nx, ny) && b[ny][nx] && b[ny][nx].color === opp) {
                pseudo.push({ fromX: x, fromY: y, toX: nx, toY: ny, captured: b[ny][nx] });
              }
            }
          } else if (p.type === 'n') {
            const d = [[-2,-1],[-2,1],[-1,-2],[-1,2],[1,-2],[1,2],[2,-1],[2,1]];
            for (const [dx, dy] of d) {
              const nx = x + dx, ny = y + dy;
              if (inBounds(nx, ny) && (!b[ny][nx] || b[ny][nx].color === opp)) {
                pseudo.push({ fromX: x, fromY: y, toX: nx, toY: ny, captured: b[ny][nx] });
              }
            }
          } else if (p.type === 'k') {
            for (let dy = -1; dy <= 1; dy++) {
              for (let dx = -1; dx <= 1; dx++) {
                if (dx === 0 && dy === 0) continue;
                const nx = x + dx, ny = y + dy;
                if (inBounds(nx, ny) && (!b[ny][nx] || b[ny][nx].color === opp)) {
                  pseudo.push({ fromX: x, fromY: y, toX: nx, toY: ny, captured: b[ny][nx] });
                }
              }
            }
            const homeY = color === WHITE ? 7 : 0;
            const canK = color === WHITE ? castling.wk : castling.bk;
            const canQ = color === WHITE ? castling.wq : castling.bq;
            if (x === 4 && y === homeY && !isSquareAttacked(b, 4, homeY, opp)) {
              if (canK && !b[homeY][5] && !b[homeY][6] && b[homeY][7]?.type === 'r' &&
                  !isSquareAttacked(b, 5, homeY, opp) && !isSquareAttacked(b, 6, homeY, opp)) {
                pseudo.push({ fromX: 4, fromY: homeY, toX: 6, toY: homeY, captured: null, castle: 'O-O' });
              }
              if (canQ && !b[homeY][3] && !b[homeY][2] && !b[homeY][1] && b[homeY][0]?.type === 'r' &&
                  !isSquareAttacked(b, 3, homeY, opp) && !isSquareAttacked(b, 2, homeY, opp)) {
                pseudo.push({ fromX: 4, fromY: homeY, toX: 2, toY: homeY, captured: null, castle: 'O-O-O' });
              }
            }
          } else {
            const dirs = [];
            if (p.type === 'r' || p.type === 'q') dirs.push([1,0],[-1,0],[0,1],[0,-1]);
            if (p.type === 'b' || p.type === 'q') dirs.push([1,1],[1,-1],[-1,1],[-1,-1]);
            for (const [dx, dy] of dirs) {
              let nx = x + dx, ny = y + dy;
              while (inBounds(nx, ny)) {
                if (!b[ny][nx]) {
                  pseudo.push({ fromX: x, fromY: y, toX: nx, toY: ny, captured: null });
                } else {
                  if (b[ny][nx].color === opp) {
                    pseudo.push({ fromX: x, fromY: y, toX: nx, toY: ny, captured: b[ny][nx] });
                  }
                  break;
                }
                nx += dx; ny += dy;
              }
            }
          }
        }
      }
  
      const legal = [];
      for (const m of pseudo) {
        const applied = applyMoveRaw(b, m, castling);
        if (!isInCheck(applied.board, color)) {
          const uci = `${sqName(m.fromX, m.fromY)}${sqName(m.toX, m.toY)}`;
          const toSq = sqName(m.toX, m.toY);
          const fromSq = sqName(m.fromX, m.fromY);
          const moved = b[m.fromY][m.fromX];
          const prefix = m.castle ? m.castle : (moved.type === 'p' ? '' : moved.type.toUpperCase());
          const san = m.castle
            ? m.castle
            : `${prefix}${moved.type === 'p' && m.captured ? fromSq[0] : ''}${m.captured ? 'x' : ''}${toSq}${isInCheck(applied.board, opp) ? '+' : ''}`;
          legal.push({ ...m, uci, san, applied });
        }
      }
      return legal;
    }
  
    function computeBoardMetrics(b, focalColor, oppColor) {
      let fMat = 0, oMat = 0;
      const focalPieces = [];
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const p = b[y][x];
          if (!p) continue;
          if (p.type !== 'k') {
            if (p.color === focalColor) fMat += PIECE_VALUES[p.type] / 100;
            else oMat += PIECE_VALUES[p.type] / 100;
          }
          if (p.color === focalColor) focalPieces.push({ x, y, z: morton2D(x, y), type: p.type });
        }
      }
  
      let zLinks = 0;
      for (let i = 0; i < focalPieces.length; i++) {
        for (let j = i + 1; j < focalPieces.length; j++) {
          const dz = Math.abs(focalPieces[i].z - focalPieces[j].z);
          const dist = Math.hypot(focalPieces[i].x - focalPieces[j].x, focalPieces[i].y - focalPieces[j].y);
          if (dz <= 6 && dist <= 2.3) zLinks++;
        }
      }
  
      const ok = findKing(b, oppColor);
      let kingExits = 0;
      if (ok) {
        for (let dy = -1; dy <= 1; dy++) {
          for (let dx = -1; dx <= 1; dx++) {
            if (dx === 0 && dy === 0) continue;
            const nx = ok.x + dx, ny = ok.y + dy;
            if (inBounds(nx, ny) && (!b[ny][nx] || b[ny][nx].color === focalColor) && !isSquareAttacked(b, nx, ny, focalColor)) {
              kingExits++;
            }
          }
        }
      }
  
      return { fMat: Math.round(fMat), oMat: Math.round(oMat), zLinks, kingExits };
    }
  
    // Move evaluation prioritizing:
    // - Safe tit-for-tat in the first 10 moves (plyCount < 10)
    // - Attacking is riskier than defending: do not attack until forced ("mustAttack")
    // - Always prefer safe/favorable trades when possible
    function evaluateMoveMzmoSim(m, color, castling, plyCount, attackCtx, branchingCtx) {
      const opp = color === WHITE ? BLACK : WHITE;
      const oppKing = findKing(m.applied.board, opp);
      const mid = 3.5;
      const maxDist = Math.hypot(mid, mid);
      const nb = m.applied.board;
      const movedPiece = nb[m.toY][m.toX];
      let score = 0;
      let reason = 'Safe Defense / Z-Link';
  
      const ctx = attackCtx || evaluateAttackNecessity(
        m.applied.board,
        color,
        m.applied.castling,
        plyCount,
        { aggressive: false, isCapture: false, isCheck: false }
      );
      const givesCheck = isInCheck(nb, opp);
      const destAttackedByOpp = isSquareAttacked(nb, m.toX, m.toY, opp);
      const destDefendedBySelf = isSquareAttacked(nb, m.toX, m.toY, color);
  
      // Classify whether this move is an attacking move (capture, check, or deep advance into enemy territory)
      const advancesIntoEnemyHalf =
        movedPiece.type !== 'p' &&
        ((color === WHITE && m.toY <= 3 && m.fromY > 3) || (color === BLACK && m.toY >= 4 && m.fromY < 4));
      const isAttackingMove = Boolean(m.captured) || givesCheck || advancesIntoEnemyHalf;
  
      // 1. Tactical Exchange Safety & Preferring Trades When Possible
      if (m.captured) {
        const capVal = PIECE_VALUES[m.captured.type];
        const movedVal = PIECE_VALUES[movedPiece.type];
        score += capVal * 1.15;
  
        const highMobility = Boolean(branchingCtx && branchingCtx.highAvailabilitySparseGood);
        const tradeBoost = highMobility ? 95 : 0;
  
        // Prefer trading when equal or favorable and our capturing piece is defended or safe
        if (!destAttackedByOpp) {
          score += 110 + tradeBoost;
          reason = `Safe Capture ${m.captured.type.toUpperCase()}`;
        } else if (destDefendedBySelf && capVal >= movedVal - 60) {
          // Equal or winning trade under defense is strongly preferred over passive shuffling
          score += 145 + tradeBoost;
          reason = highMobility ? `Early/Sparse Trade (${m.captured.type.toUpperCase()})` : `Prefer Trade (${m.captured.type.toUpperCase()})`;
        } else if (destDefendedBySelf) {
          score += 45 + Math.round(tradeBoost * 0.6);
          reason = `Trade ${m.captured.type.toUpperCase()}`;
        }
      }
      if (movedPiece.type === 'p' && (m.toY === 0 || m.toY === 7)) {
        score += 800;
        reason = 'Pawn Promotion';
      }
      if (destAttackedByOpp) {
        if (!destDefendedBySelf) {
          score -= PIECE_VALUES[movedPiece.type] * 0.95; // Undefended drop
        } else {
          // Penalize trading a higher-value piece into a pawn/minor defender
          score -= Math.max(0, PIECE_VALUES[movedPiece.type] - 120) * 0.65;
        }
      }
  
      // Check if moving this piece left another friendly piece hanging (including Queen)
      // or exposed to a pawn capture—especially any piece in or supporting the center.
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const fp = nb[y][x];
          if (fp && fp.color === color && fp.type !== 'k' && fp.type !== 'p') {
            const isCenterPiece = x >= 2 && x <= 5 && y >= 2 && y <= 5;
            const pawnThreat = isAttackedByPawn(nb, x, y, opp);
            if (isSquareAttacked(nb, x, y, opp) && !isSquareAttacked(nb, x, y, color)) {
              const hangWeight = fp.type === 'q' ? 0.95 : (isCenterPiece ? 0.9 : 0.55);
              score -= PIECE_VALUES[fp.type] * hangWeight;
            } else if (pawnThreat && isCenterPiece) {
              // Even if defended, allowing an enemy pawn to capture a central piece is risky
              score -= PIECE_VALUES[fp.type] * 0.55;
            }
          }
        }
      }
  
      const centralPawnRisk = evaluateCentralPawnCaptureRisk(nb, color, opp);
      if (centralPawnRisk > 0) {
        score -= centralPawnRisk;
        if (!m.captured && !givesCheck) {
          reason = 'Central Pawn Capture Risk';
        }
      }
  
      // Early-game Queen restraint: heavily penalize moving the Queen before mid-game (ply < 24)
      // unless capturing or delivering check, so minor pieces & center/ring develop first.
      if (movedPiece.type === 'q' && plyCount < 24 && !m.captured && !givesCheck) {
        const earlyQueenPenalty = Math.round(420 * (1 - plyCount / 24)) + 140;
        score -= earlyQueenPenalty;
      }
  
      // Fork creation & fork exposure accounting
      const forkBonus = evaluateForkPotential(nb, m.toX, m.toY, color);
      if (forkBonus.targets >= 2) {
        const forkReward = Math.round(forkBonus.value * 0.42);
        score += forkReward;
        if (!m.captured && movedPiece.type !== 'q') {
          reason = `Fork (${forkBonus.targets} targets)`;
        }
      }
  
      const queenThreat = detectQueenThreatAfterMove(nb, color, opp, m.applied.castling);
      if (queenThreat.penalty > 0) {
        score -= queenThreat.penalty;
        if (!m.captured && !givesCheck) {
          reason = queenThreat.canTakeQueen
            ? `Allows ${queenThreat.attackerType === 'n' ? 'Knight' : 'Piece'} to Take Queen`
            : 'Queen Exposed Risk';
        }
      }
  
      const incomingForkRisk = detectIncomingForkRisk(nb, color, opp, m.applied.castling);
      if (incomingForkRisk > 0) {
        score -= incomingForkRisk;
      }
  
      // Gambit accounting: penalize uncompensated gambits/sacrifices, while allowing
      // early pawn-for-center gambits only with a controlled penalty.
      if (isUncompensatedGambit(m, color, plyCount)) {
        const gambitPenalty = movedPiece.type === 'p' ? 135 : 340;
        score -= gambitPenalty;
        if (!m.captured && !givesCheck) {
          reason = movedPiece.type === 'p' ? 'Pawn Gambit (uncomp.)' : 'Piece Sacrifice Risk';
        }
      }
  
      // 2. Attacking Is Riskier Than Defending: Do Not Attack Until Forced ("Have To")
      if (isAttackingMove && !ctx.mustAttack) {
        // Unforced attacks carry a risk penalty; safe trades (equal/better) are exempted from heavy attack penalty
        const isSafeTrade = Boolean(m.captured) && (!destAttackedByOpp || (destDefendedBySelf && PIECE_VALUES[m.captured.type] >= PIECE_VALUES[movedPiece.type] - 40));
        if (!isSafeTrade) {
          score -= ctx.inOpeningTitForTat ? 145 : 95;
          if (!m.captured) {
            reason = 'Hold Defense (No Need to Attack)';
          }
        }
      }
  
      // 3. Early Opening Tit-for-Tat Discipline (exits once ply >= 8, material falls behind, or active counterplay is needed)
      if (ctx.inOpeningTitForTat) {
        const oppWasAggressive = Boolean(ctx.oppAggression && ctx.oppAggression.aggressive);
        if (oppWasAggressive) {
          if (m.captured && (!destAttackedByOpp || destDefendedBySelf)) {
            score += 95;
            reason = 'Tit-for-Tat Safe Trade';
          } else if (destDefendedBySelf && !destAttackedByOpp) {
            score += 55;
            reason = 'Tit-for-Tat Safe Guard';
          }
        } else {
          if (advancesIntoEnemyHalf && !m.captured) {
            score -= 65;
          }
          if (destDefendedBySelf && !destAttackedByOpp && movedPiece.type !== 'q' && (m.toX >= 2 && m.toX <= 5)) {
            score += 35;
            reason = 'Safe Tit-for-Tat Setup';
          }
        }
      } else {
        // Out of tit-for-tat: reward piece mobilization, castling, and contesting central/key squares
        if (movedPiece.type === 'n' || movedPiece.type === 'b') {
          const homeRank = color === WHITE ? 7 : 0;
          if (m.fromY === homeRank && m.toY !== homeRank) {
            score += 48;
            if (!m.captured && !givesCheck) reason = 'Develop Minor Piece';
          }
        }
        // Penalize passive edge/flank pawn nudges (a/h files) that don't attack or develop
        if (movedPiece.type === 'p' && (m.toX === 0 || m.toX === 7) && !m.captured && !givesCheck) {
          score -= 75;
          reason = 'Avoid Passive Flank Pawn';
        }
      }
  
      // 4. Middle-Out Core Containment & Later Center Release (chains gravitate elsewhere over time)
      const distCenter = Math.hypot(m.toX - mid, m.toY - mid);
      const normCenter = 1 - distCenter / maxDist;
      // Center value starts strong and gradually decays, turning slightly negative late so chains release the middle
      const centerWeight = Math.max(-35, 115 - plyCount * 3.1);
      const coreBonus = plyCount < 24 ? 26 : (plyCount < 38 ? Math.round(26 * (1 - (plyCount - 24) / 14)) : -18);
      const inCore = m.toX >= 2 && m.toX <= 5 && m.toY >= 2 && m.toY <= 5;
  
      if (movedPiece.type !== 'k' || plyCount > 55) {
        score += normCenter * centerWeight;
        if (inCore) {
          score += coreBonus;
          if (!m.captured && score > 0 && plyCount < 28) reason = 'Defensive Core (c3-f6)';
          else if (!m.captured && plyCount >= 34 && coreBonus < 0) reason = 'Release Center / Shift Chain';
        } else if (plyCount >= 32 && movedPiece.type !== 'k') {
          // Reward chains/pieces shifting toward active files, flanks, or forward endgame targets
          score += 22;
        }
      } else if (plyCount <= 45) {
        if (Math.abs(m.toX - m.fromX) === 2) {
          score += 75;
          reason = 'King Ring Castle';
        } else {
          score -= 45;
        }
      }
  
      if ((movedPiece.type === 'n' || movedPiece.type === 'b') && (m.toX === 0 || m.toX === 7)) {
        score -= 32;
      }
  
      // 5. King Ring & Escape-Square Sealing (K_ring) — extra weight when forced to attack
      if (givesCheck) {
        score += ctx.mustAttack ? 65 : 20;
        if (ctx.mustAttack) reason = 'Forced Check + Ring Pinch';
      }
      if (oppKing) {
        let openExits = 0;
        let sealedExits = 0;
        for (let dy = -1; dy <= 1; dy++) {
          for (let dx = -1; dx <= 1; dx++) {
            if (dx === 0 && dy === 0) continue;
            const kx = oppKing.x + dx, ky = oppKing.y + dy;
            if (!inBounds(kx, ky)) {
              sealedExits++;
            } else if (isSquareAttacked(nb, kx, ky, color)) {
              sealedExits++;
            } else if (!nb[ky][kx]) {
              openExits++;
            }
          }
        }
        const ringWeight = ctx.mustAttack ? 16 : 6;
        score += sealedExits * ringWeight - openExits * 8;
        const distToOppKing = Math.hypot(m.toX - oppKing.x, m.toY - oppKing.y);
        if (movedPiece.type !== 'k' && movedPiece.type !== 'p') {
          score += Math.max(0, (7 - distToOppKing) * (ctx.mustAttack ? 7 : 2));
        }
        if (!m.captured && !givesCheck && sealedExits >= 3 && ctx.mustAttack) {
          reason = `King Ring Seal (${sealedExits} exits)`;
        }
      }
  
      // 6. Morton Z-Order Piece & Pawn Coupling (Z_cohesion: |Z - Z'| <= 6)
      const zHere = morton2D(m.toX, m.toY);
      let zCohesion = 0;
      for (let dy = -2; dy <= 2; dy++) {
        for (let dx = -2; dx <= 2; dx++) {
          if (dx === 0 && dy === 0) continue;
          const nx = m.toX + dx, ny = m.toY + dy;
          if (!inBounds(nx, ny)) continue;
          const neighbor = nb[ny][nx];
          if (neighbor && neighbor.color === color) {
            const zDiff = Math.abs(morton2D(nx, ny) - zHere);
            if (zDiff <= 6) {
              zCohesion += 16;
            }
          }
        }
      }
      if (destDefendedBySelf) zCohesion += 24;
      score += Math.min(zCohesion, 64);
  
      // 7. Threatening Opponent High-Value Pieces (Tempo Squeeze) — tempered unless forced to attack
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const op = nb[y][x];
          if (op && op.color === opp && op.type !== 'k' && op.type !== 'p') {
            if (isSquareAttacked(nb, x, y, color)) {
              score += PIECE_VALUES[op.type] * (ctx.mustAttack ? 0.1 : 0.03);
            }
          }
        }
      }
  
      score += (zHere % 7) * 0.15;
  
      return { ...m, score: Math.round(score), zTo: zHere, reason };
    }
  
    function rankMzmoMoves(b, color, castling, plyCount, oppAggression) {
      const t0 = performance.now();
      const legal = generateLegalMoves(b, color, castling);
      const attackCtx = evaluateAttackNecessity(b, color, castling, plyCount, oppAggression);
      const preliminary = legal.map((m) =>
        evaluateMoveMzmoSim(m, color, castling, plyCount, attackCtx, { highAvailabilitySparseGood: false })
      );
      const goodCount = preliminary.filter((rm) => rm.score >= 85).length;
      const highAvailabilitySparseGood = legal.length >= 26 && goodCount <= 3;
  
      const ranked = highAvailabilitySparseGood
        ? legal
            .map((m) =>
              evaluateMoveMzmoSim(m, color, castling, plyCount, attackCtx, { highAvailabilitySparseGood: true })
            )
            .sort((aMove, bMove) => bMove.score - aMove.score)
        : preliminary.sort((aMove, bMove) => bMove.score - aMove.score);
  
      return { ranked, evalMs: performance.now() - t0 };
    }
  
    function estimateWinComparison(b, myColor, castling, plyCount) {
      const oppColor = myColor === WHITE ? BLACK : WHITE;
      const met = computeBoardMetrics(b, myColor, oppColor);
      const myMob = generateLegalMoves(b, myColor, castling).length;
      const oppMob = generateLegalMoves(b, oppColor, castling).length;
  
      let myCore = 0, oppCore = 0;
      for (let y = 2; y <= 5; y++) {
        for (let x = 2; x <= 5; x++) {
          const p = b[y][x];
          if (!p || p.type === 'k') continue;
          if (p.color === myColor) myCore += 1;
          else oppCore += 1;
        }
      }
  
      const diffPoints =
        (met.fMat - met.oMat) * 1.15 +
        (myCore - oppCore) * 0.85 +
        (myMob - oppMob) * 0.14 +
        (met.zLinks - 2) * 0.35 -
        met.kingExits * 0.25 +
        (isInCheck(b, oppColor) ? 1.1 : 0) -
        (isInCheck(b, myColor) ? 1.1 : 0);
  
      const myWinFloat = 1 / (1 + Math.exp(-diffPoints / 3.2));
      const drawPct = Math.max(3, Math.min(18, Math.round(15 - plyCount * 0.12)));
      const rem = 100 - drawPct;
      const myWinPct = Math.max(2, Math.min(rem - 2, Math.round(myWinFloat * rem)));
      const oppWinPct = Math.max(1, 100 - myWinPct - drawPct);
  
      return { myWinPct, oppWinPct, drawPct, met };
    }
  
    function classifyOpponentStrategy(b, oppColor, castling, plyCount) {
      let flankMoves = 0;
      let captureMoves = 0;
      let centerPieces = 0;
  
      for (let y = 2; y <= 5; y++) {
        for (let x = 2; x <= 5; x++) {
          const p = b[y][x];
          if (p && p.color === oppColor && p.type !== 'k') centerPieces++;
        }
      }
  
      const oppLegal = generateLegalMoves(b, oppColor, castling);
      for (const m of oppLegal) {
        if (m.toX <= 1 || m.toX >= 6) flankMoves++;
        if (m.captured) captureMoves++;
      }
  
      // Detect gambit / aggressive sacrifice posture by opponent
      let oppForkThreats = 0;
      for (const om of oppLegal) {
        const fk = evaluateForkPotential(om.applied.board, om.toX, om.toY, oppColor);
        if (fk.targets >= 2) oppForkThreats++;
      }
      if (oppForkThreats >= 1 && plyCount <= 28) {
        return 'Tactical Fork / Gambit Probe';
      }
      if (plyCount <= 20 && centerPieces === 0 && captureMoves >= 1) {
        return 'Gambit / Early Aggression';
      }
  
      if (captureMoves >= 2 || (plyCount > 24 && captureMoves >= 1)) {
        return 'Greedy Capture / Exchange';
      }
      if (oppLegal.length > 0 && flankMoves / oppLegal.length >= 0.45 && centerPieces <= 1) {
        return 'Flank / Edge Expansion';
      }
      if (centerPieces >= 2) {
        return 'Middle-Out Core Contest';
      }
      return 'Unstructured / Random Drift';
    }
  
    function updateCastlingFromMove(castling, fromX, fromY, toX, toY, piece) {
      const nc = { ...castling };
      if (!piece) return nc;
      if (piece.type === 'k') {
        if (piece.color === WHITE) { nc.wk = false; nc.wq = false; }
        else { nc.bk = false; nc.bq = false; }
      }
      if (fromX === 0 && fromY === 7) nc.wq = false;
      if (fromX === 7 && fromY === 7) nc.wk = false;
      if (fromX === 0 && fromY === 0) nc.bq = false;
      if (fromX === 7 && fromY === 0) nc.bk = false;
      if (toX === 0 && toY === 7) nc.wq = false;
      if (toX === 7 && toY === 7) nc.wk = false;
      if (toX === 0 && toY === 0) nc.bq = false;
      if (toX === 7 && toY === 0) nc.bk = false;
      return nc;
    }
  
    function inferMoveBetweenBoards(prevBoard, nextBoard, moverColor) {
      if (!prevBoard || !nextBoard) return null;
      const froms = [];
      const tos = [];
      let captured = null;
  
      for (let y = 0; y < 8; y++) {
        for (let x = 0; x < 8; x++) {
          const before = prevBoard[y][x];
          const after = nextBoard[y][x];
          if (before && before.color === moverColor && (!after || after.color !== moverColor || after.type !== before.type)) {
            froms.push({ x, y, piece: before });
          }
          if (after && after.color === moverColor && (!before || before.color !== moverColor)) {
            tos.push({ x, y, piece: after });
          }
          if (before && before.color !== moverColor && (!after || after.color !== before.color)) {
            captured = before;
          }
        }
      }
  
      if (!froms.length || !tos.length) return null;
      const from = froms[0];
      const to = tos.find((t) => t.piece.type === from.piece.type) || tos[0];
      const fromSq = sqName(from.x, from.y);
      const toSq = sqName(to.x, to.y);
      const prefix = from.piece.type === 'p' ? '' : from.piece.type.toUpperCase();
      const san = `${prefix}${from.piece.type === 'p' && captured ? fromSq[0] : ''}${captured ? 'x' : ''}${toSq}`;
      return {
        side: moverColor,
        fromX: from.x,
        fromY: from.y,
        toX: to.x,
        toY: to.y,
        piece: from.piece,
        uci: `${fromSq}${toSq}`,
        san,
        zTo: morton2D(to.x, to.y)
      };
    }
  
    function recordOutcomeIfFinished(info) {
      if (!info.outcome) return;
      if (state.lastRecordedOutcomeGameId === state.gameId) return;
      state.lastRecordedOutcomeGameId = state.gameId;
  
      const plan = state.predictedOppPlan || 'Unstructured / Random Drift';
      state.oppHistory.games += 1;
      if (!state.oppHistory.plans[plan]) {
        state.oppHistory.plans[plan] = { seen: 0, wins: 0, losses: 0, draws: 0 };
      }
      state.oppHistory.plans[plan].seen += 1;
  
      if (info.outcome === 'win') {
        state.oppHistory.wins += 1;
        state.oppHistory.plans[plan].losses += 1;
      } else if (info.outcome === 'loss') {
        state.oppHistory.losses += 1;
        state.oppHistory.plans[plan].wins += 1;
      } else {
        state.oppHistory.draws += 1;
        state.oppHistory.plans[plan].draws += 1;
      }
  
      saveOppHistory();
    }
  
    function buildMzmoBoardSvg(board, myColor, bestMove, showZ) {
      const isFlipped = myColor === BLACK;
      const size = 240;
      const sq = size / 8;
      let rects = '';
      let piecesSvg = '';
  
      for (let vr = 0; vr < 8; vr++) {
        const by = isFlipped ? 7 - vr : vr;
        for (let vc = 0; vc < 8; vc++) {
          const bx = isFlipped ? 7 - vc : vc;
          const isDark = (bx + by) % 2 === 1;
          const isCore = bx >= 2 && bx <= 5 && by >= 2 && by <= 5;
          let fill = isDark ? (isCore ? '#141b33' : '#0c1020') : (isCore ? '#1c2647' : '#13192e');
          if (bestMove && bestMove.fromX === bx && bestMove.fromY === by) fill = '#155e75';
          if (bestMove && bestMove.toX === bx && bestMove.toY === by) fill = '#065f46';
  
          rects += `<rect x="${vc * sq}" y="${vr * sq}" width="${sq}" height="${sq}" fill="${fill}" />`;
  
          const p = board[by][bx];
          if (p) {
            const glyph = UNICODE_PIECES[p.color + p.type] || '';
            const pColor = p.color === WHITE ? '#e8f9ff' : '#c084fc';
            piecesSvg += `<text x="${vc * sq + sq / 2}" y="${vr * sq + sq / 2 + 1}" text-anchor="middle" dominant-baseline="central" fill="${pColor}" font-size="18" font-family="DejaVu Sans, Segoe UI Symbol, serif">${glyph}</text>`;
          }
        }
      }
  
      // Central 4x4 MZMO Core (c3-f6)
      const coreStartVc = isFlipped ? 7 - 5 : 2;
      const coreStartVr = isFlipped ? 7 - 5 : 2;
      const coreBoxSvg = `<rect x="${coreStartVc * sq}" y="${coreStartVr * sq}" width="${4 * sq}" height="${4 * sq}" fill="none" stroke="rgba(0,240,255,0.45)" stroke-width="1.2" stroke-dasharray="3,2" />`;
  
      // 64-point Morton Z-order curve overlay
      let zCurveSvg = '';
      if (showZ) {
        const pts = [];
        for (let by = 0; by < 8; by++) {
          for (let bx = 0; bx < 8; bx++) {
            const vc = isFlipped ? 7 - bx : bx;
            const vr = isFlipped ? 7 - by : by;
            pts.push({
              z: morton2D(bx, by),
              cx: vc * sq + sq / 2,
              cy: vr * sq + sq / 2
            });
          }
        }
        pts.sort((a, b) => a.z - b.z);
        const d = pts.map((pt, i) => `${i === 0 ? 'M' : 'L'}${pt.cx.toFixed(1)},${pt.cy.toFixed(1)}`).join(' ');
        zCurveSvg = `<path d="${d}" fill="none" stroke="rgba(0,240,255,0.22)" stroke-width="1" />`;
      }
  
      return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" style="display:block;border:1px solid #1d2440;border-radius:6px;background:#070a12;">${rects}${coreBoxSvg}${zCurveSvg}${piecesSvg}</svg>`;
    }
  
    function ensureSidePanel() {
      if (document.getElementById('chessplayer-mzmo-panel')) return;
  
      const panel = document.createElement('aside');
      panel.id = 'chessplayer-mzmo-panel';
      panel.style.cssText = [
        'position:fixed',
        'bottom:12px',
        'right:12px',
        'width:308px',
        'max-height:calc(100vh - 28px)',
        'z-index:99999',
        'background:#090d16',
        'color:#e8edff',
        'border:1px solid #00f0ff',
        'border-radius:10px',
        'box-shadow:0 10px 30px rgba(0,0,0,0.75)',
        'font:12px/1.35 system-ui,-apple-system,sans-serif',
        'display:flex',
        'flex-direction:column',
        'overflow:hidden'
      ].join(';');
  
      panel.innerHTML = `
        <div style="display:flex;align-items:center;justify-content:space-between;padding:8px 10px;background:#0f172a;border-bottom:1px solid #1e293b;">
          <div style="display:flex;align-items:center;gap:6px;">
            <span style="width:8px;height:8px;border-radius:50%;background:#14f195;display:inline-block;"></span>
            <strong style="font:700 12px/1 monospace;color:#00f0ff;letter-spacing:0.4px;">MZMO-CHESS GUIDE</strong>
          </div>
          <div style="display:flex;gap:4px;">
            <button id="mzmo-z-btn" style="background:#161d33;color:#00f0ff;border:1px solid #00f0ff;border-radius:4px;padding:2px 5px;font:700 10px monospace;cursor:pointer;">Z: ON</button>
            <button id="mzmo-board-btn" style="background:#161d33;color:#14f195;border:1px solid #14f195;border-radius:4px;padding:2px 5px;font:700 10px monospace;cursor:pointer;">Board: ON</button>
            <button id="mzmo-collapse-btn" style="background:#161d33;color:#cbd5e1;border:1px solid #334155;border-radius:4px;padding:2px 5px;font:700 10px monospace;cursor:pointer;">Hide</button>
          </div>
        </div>
        <div id="mzmo-panel-body" style="padding:9px 10px;overflow-y:auto;display:flex;flex-direction:column;gap:8px;">
          <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:4px;background:#0f172a;padding:3px;border-radius:6px;border:1px solid #1e293b;">
            <button data-mzmo-tab="guide" class="mzmo-tab-btn" style="background:#1d4ed8;color:#fff;border:none;border-radius:4px;padding:4px 0;font:700 10px monospace;cursor:pointer;">Guide</button>
            <button data-mzmo-tab="log" class="mzmo-tab-btn" style="background:transparent;color:#94a3b8;border:none;border-radius:4px;padding:4px 0;font:700 10px monospace;cursor:pointer;">Log</button>
            <button data-mzmo-tab="opp" class="mzmo-tab-btn" style="background:transparent;color:#94a3b8;border:none;border-radius:4px;padding:4px 0;font:700 10px monospace;cursor:pointer;">Opp Stats</button>
          </div>
          <div id="mzmo-tab-content"></div>
        </div>
      `;
  
      document.body.appendChild(panel);
  
      document.getElementById('mzmo-z-btn').addEventListener('click', () => {
        state.showZOverlay = !state.showZOverlay;
        const zBtn = document.getElementById('mzmo-z-btn');
        if (zBtn) {
          zBtn.textContent = state.showZOverlay ? 'Z: ON' : 'Z: OFF';
          zBtn.style.color = state.showZOverlay ? '#00f0ff' : '#94a3b8';
          zBtn.style.borderColor = state.showZOverlay ? '#00f0ff' : '#475569';
        }
        tick();
      });
  
      document.getElementById('mzmo-board-btn').addEventListener('click', () => {
        state.showBoard = !state.showBoard;
        const bBtn = document.getElementById('mzmo-board-btn');
        if (bBtn) {
          bBtn.textContent = state.showBoard ? 'Board: ON' : 'Board: OFF';
          bBtn.style.color = state.showBoard ? '#14f195' : '#94a3b8';
          bBtn.style.borderColor = state.showBoard ? '#14f195' : '#475569';
        }
        tick();
      });
  
      document.getElementById('mzmo-collapse-btn').addEventListener('click', () => {
        state.collapsed = !state.collapsed;
        const body = document.getElementById('mzmo-panel-body');
        const cBtn = document.getElementById('mzmo-collapse-btn');
        if (body) body.style.display = state.collapsed ? 'none' : 'flex';
        if (cBtn) cBtn.textContent = state.collapsed ? 'Show' : 'Hide';
      });
  
      panel.querySelectorAll('.mzmo-tab-btn').forEach((btn) => {
        btn.addEventListener('click', () => {
          state.activeTab = btn.getAttribute('data-mzmo-tab') || 'guide';
          panel.querySelectorAll('.mzmo-tab-btn').forEach((b) => {
            const active = b.getAttribute('data-mzmo-tab') === state.activeTab;
            b.style.background = active ? '#1d4ed8' : 'transparent';
            b.style.color = active ? '#fff' : '#94a3b8';
          });
          tick();
        });
      });
    }
  
    function renderPanel(info, rankedMoves, comp, oppPlan) {
      ensureSidePanel();
      const container = document.getElementById('mzmo-tab-content');
      if (!container) return;
  
      if (!info) {
        container.innerHTML = `<div style="color:#94a3b8;font:11px monospace;padding:8px 0;">Waiting for board on /game/*...</div>`;
        return;
      }
  
      const best = rankedMoves[0] || null;
      const alts = rankedMoves.slice(1, 5);
      const met = comp.met;
  
      const winCompareHtml = `
        <div style="background:#0f172a;border:1px solid #1e293b;border-radius:7px;padding:7px 8px;">
          <div style="display:flex;justify-content:space-between;font:700 10px monospace;margin-bottom:4px;">
            <span style="color:#14f195;">You: ${comp.myWinPct}%</span>
            <span style="color:#94a3b8;">Draw: ${comp.drawPct}%</span>
            <span style="color:#f43f5e;">Opp: ${comp.oppWinPct}%</span>
          </div>
          <div style="height:7px;border-radius:4px;overflow:hidden;display:flex;background:#1e293b;">
            <div style="width:${comp.myWinPct}%;background:#14f195;"></div>
            <div style="width:${comp.drawPct}%;background:#64748b;"></div>
            <div style="width:${comp.oppWinPct}%;background:#f43f5e;"></div>
          </div>
          <div style="display:flex;justify-content:space-between;font:9px monospace;color:#94a3b8;margin-top:4px;">
            <span>Mat ${met.fMat} vs ${met.oMat}</span>
            <span>Z-Links: ${met.zLinks}</span>
            <span>Opp Exits: ${met.kingExits}</span>
            <span>${state.lastEvalMs.toFixed(2)}ms</span>
          </div>
        </div>
      `;
  
      const boardHtml = state.showBoard
        ? `<div style="display:flex;flex-direction:column;align-items:center;gap:4px;background:#0f172a;border:1px solid #1e293b;border-radius:7px;padding:7px;">
             <div style="width:100%;display:flex;justify-content:space-between;font:700 10px monospace;color:#94a3b8;">
               <span>8x8 CORE + Z-LATTICE</span>
               <span style="color:#00f0ff;">${oppPlan}</span>
             </div>
             ${buildMzmoBoardSvg(info.board, info.myColor, best, state.showZOverlay)}
           </div>`
        : '';
  
      if (state.activeTab === 'guide') {
        const bestHtml = best
          ? `<div style="background:#0f172a;border:1px solid #00f0ff;border-radius:7px;padding:7px 8px;">
               <div style="font:700 10px monospace;color:#00f0ff;">BEST MOVE (${info.isYourTurn ? 'YOUR TURN' : 'OPP TURN'})</div>
               <div style="display:flex;justify-content:space-between;align-items:baseline;margin-top:2px;">
                 <span style="font:700 15px monospace;color:#fff;">${best.san} <span style="font-size:11px;color:#94a3b8;">(${best.uci} @Z${best.zTo})</span></span>
                 <span style="font:700 10px monospace;color:#14f195;">C=${best.score}</span>
               </div>
               <div style="font:10px monospace;color:#cbd5e1;margin-top:2px;">${best.reason}</div>
             </div>`
          : `<div style="color:#94a3b8;font:11px monospace;">No legal moves.</div>`;
  
        const altsHtml = alts.length
          ? `<div style="background:#0f172a;border:1px solid #1e293b;border-radius:7px;padding:7px 8px;">
               <div style="font:700 10px monospace;color:#94a3b8;margin-bottom:4px;">OTHER LEGAL MOVES</div>
               <div style="display:flex;flex-direction:column;gap:3px;">
                 ${alts.map((m) => `
                   <div style="display:flex;justify-content:space-between;font:11px monospace;padding:2px 4px;background:#131c31;border-radius:4px;">
                     <span><strong style="color:#e2e8f0;">${m.san}</strong> <span style="color:#64748b;">${m.uci} @Z${m.zTo}</span></span>
                     <span style="color:#94a3b8;">${m.reason} (${m.score})</span>
                   </div>
                 `).join('')}
               </div>
             </div>`
          : '';
  
        container.innerHTML = `${winCompareHtml}${bestHtml}${boardHtml}${altsHtml}`;
        return;
      }
  
      if (state.activeTab === 'log') {
        const logItems = state.moveLog.length
          ? state.moveLog.slice().reverse().map((item) => `
              <div style="display:flex;justify-content:space-between;align-items:center;font:11px monospace;padding:4px 6px;background:#0f172a;border:1px solid #1e293b;border-radius:5px;">
                <div>
                  <span style="color:${item.side === WHITE ? '#e8f9ff' : '#c084fc'};font-weight:700;">#${item.ply} ${item.side === WHITE ? 'W' : 'B'}: ${item.san}</span>
                  <span style="color:#64748b;">(${item.uci} @Z${item.zTo})</span>
                </div>
                <span style="color:#94a3b8;font-size:10px;">${item.plan || ''}</span>
              </div>
            `).join('')
          : `<div style="color:#94a3b8;font:11px monospace;">No moves logged yet.</div>`;
  
        container.innerHTML = `
          <div style="font:700 10px monospace;color:#00f0ff;">MOVE LOG (${state.moveLog.length} PLIES)</div>
          <div style="display:flex;flex-direction:column;gap:4px;max-height:260px;overflow-y:auto;">${logItems}</div>
        `;
        return;
      }
  
      const h = state.oppHistory;
      const totalDecided = h.wins + h.losses + h.draws;
      const oppWinRate = totalDecided > 0 ? Math.round((h.losses / totalDecided) * 100) : comp.oppWinPct;
      const planEntries = Object.entries(h.plans || {});
      const planRowsHtml = planEntries.length
        ? planEntries.map(([pName, pStats]) => {
            const pTotal = (pStats.wins || 0) + (pStats.losses || 0) + (pStats.draws || 0);
            const oppRate = pTotal > 0 ? Math.round(((pStats.wins || 0) / pTotal) * 100) : null;
            return `
              <div style="background:#131c31;border-radius:5px;padding:5px 7px;font:10px monospace;">
                <div style="display:flex;justify-content:space-between;color:#e8edff;font-weight:700;">
                  <span>${pName}</span>
                  <span style="color:#00f0ff;">Seen: ${pStats.seen || 0}</span>
                </div>
                <div style="color:#94a3b8;margin-top:2px;">
                  ${pTotal > 0 ? `Opp W/L/D: ${pStats.wins || 0}/${pStats.losses || 0}/${pStats.draws || 0} (${oppRate}% opp win)` : 'In progress — recorded on finish'}
                </div>
              </div>
            `;
          }).join('')
        : `<div style="color:#94a3b8;font:10px monospace;">No completed history yet for ${info.oppName}.</div>`;
  
      container.innerHTML = `
        <div style="background:#0f172a;border:1px solid #1e293b;border-radius:7px;padding:7px 8px;">
          <div style="font:700 10px monospace;color:#00f0ff;">OPPONENT: ${info.oppName}</div>
          <div style="font:11px monospace;color:#e8edff;margin-top:3px;">Predicted Plan: <strong style="color:#14f195;">${oppPlan}</strong></div>
          <div style="font:10px monospace;color:#94a3b8;margin-top:3px;">
            Games: ${h.games} | You W-${h.wins} / L-${h.losses} / D-${h.draws} | Opp Win: ${oppWinRate}%
          </div>
        </div>
        ${boardHtml}
        <div style="background:#0f172a;border:1px solid #1e293b;border-radius:7px;padding:7px 8px;">
          <div style="font:700 10px monospace;color:#94a3b8;margin-bottom:4px;">LONG-TERM STRATEGY SUCCESS</div>
          <div style="display:flex;flex-direction:column;gap:4px;">${planRowsHtml}</div>
        </div>
      `;
    }
  
    function tick() {
      if (!isGamePageUrl()) {
        const existing = document.getElementById('chessplayer-mzmo-panel');
        if (existing) existing.remove();
        if (state.pollTimer) {
          clearInterval(state.pollTimer);
          state.pollTimer = null;
        }
        return;
      }
  
      const info = readLichessBoardState();
      if (!info) {
        renderPanel(
          null,
          [],
          { myWinPct: 50, oppWinPct: 50, drawPct: 0, met: { fMat: 39, oMat: 39, zLinks: 0, kingExits: 0 } },
          state.predictedOppPlan
        );
        return;
      }
  
      if (info.oppKey !== state.oppKey) {
        state.oppKey = info.oppKey;
        state.oppName = info.oppName;
        loadOppHistory(info.oppKey, () => tick());
      }
  
      let oppAggression = { aggressive: false, isCapture: false, isCheck: false };
      if (state.lastBoardSnapshot && !boardsEqual(state.lastBoardSnapshot, info.board)) {
        const mover = state.lastTurnColor || (info.myColor === WHITE ? BLACK : WHITE);
        if (mover === info.oppColor) {
          oppAggression = detectOpponentAggression(state.lastBoardSnapshot, info.board, info.oppColor);
        }
        const inferred = inferMoveBetweenBoards(state.lastBoardSnapshot, info.board, mover);
        if (inferred) {
          state.castling = updateCastlingFromMove(
            state.castling,
            inferred.fromX,
            inferred.fromY,
            inferred.toX,
            inferred.toY,
            inferred.piece
          );
          const planAtMove = classifyOpponentStrategy(info.board, info.oppColor, state.castling, info.plyCount);
          state.moveLog.push({
            ply: Math.max(1, info.plyCount || state.moveLog.length + 1),
            side: inferred.side,
            san: inferred.san,
            uci: inferred.uci,
            zTo: inferred.zTo,
            plan: inferred.side === info.oppColor ? planAtMove : 'MZMO Core/Ring'
          });
        }
      }
  
      state.lastBoardSnapshot = cloneBoard(info.board);
      state.lastTurnColor = info.activeSide;
  
      const oppPlan = classifyOpponentStrategy(info.board, info.oppColor, state.castling, info.plyCount);
      state.predictedOppPlan = oppPlan;
  
      recordOutcomeIfFinished(info);
  
      const { ranked, evalMs } = rankMzmoMoves(info.board, info.myColor, state.castling, info.plyCount, oppAggression);
      state.lastEvalMs = evalMs;
      const comp = estimateWinComparison(info.board, info.myColor, state.castling, info.plyCount);
      renderPanel(info, ranked, comp, oppPlan);
    }
  
    loadOppHistory(state.oppKey, () => {
      const targetRoot = document.querySelector('#main-wrap') || document.querySelector('main') || document.body;
      if (targetRoot) {
        const observer = new MutationObserver(() => tick());
        observer.observe(targetRoot, { childList: true, subtree: true });
      }
      state.pollTimer = setInterval(tick, 900);
      setTimeout(tick, 400);
    });
  })();