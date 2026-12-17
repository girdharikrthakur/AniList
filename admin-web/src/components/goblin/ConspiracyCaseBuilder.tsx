import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type {
  GoblinConspiracyCaseItem,
  GoblinPuzzleLink,
  GoblinPuzzleNode,
} from '../../types/admin';
import { extractErrorMessage } from '../../lib/errorUtils';
import { CustomSelect } from '../CustomDropdown';
import { useConfirm } from '../ConfirmModal';
import { AppButton } from '../ui/AppButton';
import {
  IconAlertTriangle,
  IconArrowDown,
  IconArrowUp,
  IconCheck,
  IconCheckCircle,
  IconEditMinimal,
  IconEye,
  IconGoblinConspiracy,
  IconGripVertical,
  IconLink,
  IconPlay,
  IconPlus,
  IconRefresh,
  IconSave,
  IconTrash,
  IconX,
} from '../MinimalistIcons';

export interface ConspiracyCaseBuilderProps {
  cases: GoblinConspiracyCaseItem[];
  canDelete: boolean;
  onCreateCase: (payload: Record<string, unknown>) => Promise<unknown>;
  onUpdateCase: (id: number, payload: Record<string, unknown>) => Promise<unknown>;
  onDeleteCase: (id: number) => Promise<void>;
  onSeedDefaults: () => Promise<unknown>;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

interface CaseDraft {
  id: number | null;
  slug: string;
  case_number: string;
  title: string;
  codename: string;
  category: string;
  difficulty: 'recruit' | 'agent' | 'mastermind';
  time_limit_seconds: number;
  priority: number;
  is_daily: boolean;
  is_active: boolean;
  briefing: string;
  confession_epilogue: string;
  nodes: GoblinPuzzleNode[];
  links: GoblinPuzzleLink[];
  distractor_hints: string[];
}

interface LineCoord {
  key: string;
  fromId: string;
  toId: string;
  x1: number;
  y1: number;
  x2: number;
  y2: number;
}

const COLUMN_META: Array<{ index: 0 | 1 | 2; title: string; subtitle: string; badgeClass: string }> = [
  {
    index: 0,
    title: 'Column 1: WHO? (Goblin)',
    subtitle: 'Which playful goblin started it?',
    badgeClass: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/25',
  },
  {
    index: 1,
    title: 'Column 2: TRICK? (What Happened)',
    subtitle: 'What funny gadget or prank did they use?',
    badgeClass: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/25',
  },
  {
    index: 2,
    title: 'Column 3: SPOT? (Where It Landed)',
    subtitle: 'What happened on the show or where is the loot?',
    badgeClass: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/25',
  },
];

const CATEGORY_OPTIONS = [
  { value: 'budget_heist', label: 'Snack & Budget Caper' },
  { value: 'filler_agenda', label: 'Bonus Episode Prank' },
  { value: 'va_cartel', label: 'Music & Voice Booth Prank' },
  { value: 'snack_heist', label: 'Studio Snack Mystery' },
  { value: 'sequel_stall', label: 'Season 2 Treasure Box' },
];

const DIFFICULTY_OPTIONS = [
  { value: 'recruit', label: 'Easy (4-6 Cards)' },
  { value: 'agent', label: 'Clever (6-9 Cards)' },
  { value: 'mastermind', label: 'Tricky (9+ Cards)' },
];

const TIME_LIMIT_OPTIONS = [
  { value: '60', label: '60s (Quick)' },
  { value: '90', label: '90s (Standard)' },
  { value: '120', label: '120s (Relaxed)' },
  { value: '180', label: '180s (Long)' },
  { value: '0', label: '0s (Chill Mode / No Timer)' },
];

const TAG_OPTIONS = [
  { value: 'WHO', label: 'WHO' },
  { value: 'TRICK', label: 'TRICK' },
  { value: 'SPOT', label: 'SPOT' },
  { value: 'Goblin', label: 'Goblin' },
  { value: 'Clue', label: 'Clue' },
  { value: 'Decoy', label: 'Decoy' },
  { value: 'Suspect', label: 'Suspect' },
  { value: 'Paper Trail', label: 'Paper Trail' },
  { value: 'Alibi', label: 'Alibi' },
  { value: 'Budget', label: 'Budget' },
];

function slugifyCase(text: string): string {
  const cleaned = text
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 72);
  return cleaned || 'goblin-case';
}

function nextNodeId(nodes: GoblinPuzzleNode[]): string {
  const existing = new Set(nodes.map((n) => n.id));
  let counter = nodes.length + 1;
  while (existing.has(`n_${counter}`)) {
    counter += 1;
  }
  return `n_${counter}`;
}

function createStarterDraft(caseIndex: number): CaseDraft {
  const padded = String(caseIndex).padStart(3, '0');
  return {
    id: null,
    slug: `goblin-mystery-${padded}`,
    case_number: `MYSTERY-${padded}`,
    title: 'Who Ate the Studio Cookies?',
    codename: 'COOKIE_CAPER',
    category: 'snack_heist',
    difficulty: 'recruit',
    time_limit_seconds: 90,
    priority: 10,
    is_daily: false,
    is_active: true,
    briefing:
      'The big jar of chocolate chip cookies disappeared right before drawing started! Connect WHO did it to their TRICK and HIDING SPOT.',
    confession_epilogue:
      'Goblin Inkwell admitted sneaking the cookie jar onto the tea cart so nobody would notice cookie crumbs on the storyboard!',
    nodes: [
      { id: 's1', column: 0, label: 'Goblin Inkwell', sublabel: 'Has chocolate crumbs on apron', tag: 'WHO' },
      { id: 's2', column: 0, label: 'Sleepy Imp Pip', sublabel: 'Only drinks warm milk (Decoy)', tag: 'Decoy' },
      { id: 'm1', column: 1, label: 'Rolled the Tea Cart', sublabel: 'Squeaky wheel tracks on floor', tag: 'TRICK' },
      { id: 'c1', column: 2, label: 'Behind the Storyboard', sublabel: 'Hidden inside an empty teacup!', tag: 'SPOT' },
    ],
    links: [
      { from_id: 's1', to_id: 'm1' },
      { from_id: 'm1', to_id: 'c1' },
    ],
    distractor_hints: ['Pip was fast asleep by the couch and never touched cookies!'],
  };
}

function caseToDraft(item: GoblinConspiracyCaseItem): CaseDraft {
  const diff: 'recruit' | 'agent' | 'mastermind' =
    item.difficulty === 'agent' || item.difficulty === 'mastermind' ? item.difficulty : 'recruit';
  return {
    id: item.id,
    slug: item.slug,
    case_number: item.case_number,
    title: item.title,
    codename: item.codename,
    category: item.category || 'budget_heist',
    difficulty: diff,
    time_limit_seconds: item.time_limit_seconds ?? 90,
    priority: item.priority ?? 10,
    is_daily: Boolean(item.is_daily),
    is_active: Boolean(item.is_active),
    briefing: item.briefing || '',
    confession_epilogue: item.confession_epilogue || '',
    nodes: item.nodes.map((n) => ({ ...n })),
    links: item.links.map((l) => ({ ...l })),
    distractor_hints: [...(item.distractor_hints || [])],
  };
}

export const ConspiracyCaseBuilder: React.FC<ConspiracyCaseBuilderProps> = ({
  cases,
  canDelete,
  onCreateCase,
  onUpdateCase,
  onDeleteCase,
  onSeedDefaults,
  onToast,
}) => {
  const confirm = useConfirm();
  const [draft, setDraft] = useState<CaseDraft>(() =>
    cases.length > 0 ? caseToDraft(cases[0]) : createStarterDraft(1)
  );
  const [slugLocked, setSlugLocked] = useState(cases.length > 0);
  const [isSaving, setIsSaving] = useState(false);
  const [wiringFromId, setWiringFromId] = useState<string | null>(null);
  const [dragNodeId, setDragNodeId] = useState<string | null>(null);
  const [dropColumn, setDropColumn] = useState<0 | 1 | 2 | null>(null);
  const [hoveredLinkKey, setHoveredLinkKey] = useState<string | null>(null);
  const [linkFromDropdown, setLinkFromDropdown] = useState<string>('');
  const [linkToDropdown, setLinkToDropdown] = useState<string>('');
  const [newHintText, setNewHintText] = useState('');
  const [playtestMode, setPlaytestMode] = useState(false);
  const [playtestPickId, setPlaytestPickId] = useState<string | null>(null);
  const [playtestSolvedKeys, setPlaytestSolvedKeys] = useState<string[]>([]);
  const [playtestMistakes, setPlaytestMistakes] = useState(0);
  const [playtestFlash, setPlaytestFlash] = useState<{ msg: string; ok: boolean } | null>(null);

  const boardRef = useRef<HTMLDivElement | null>(null);
  const cardRefs = useRef<Record<string, HTMLDivElement | null>>({});
  const [yarnCoords, setYarnCoords] = useState<LineCoord[]>([]);

  const nodeMap = useMemo(() => {
    const map = new Map<string, GoblinPuzzleNode>();
    for (const n of draft.nodes) {
      map.set(n.id, n);
    }
    return map;
  }, [draft.nodes]);

  const recomputeYarn = useCallback(() => {
    const board = boardRef.current;
    if (!board) return;
    const bRect = board.getBoundingClientRect();
    const coords: LineCoord[] = [];
    for (const link of draft.links) {
      const fromEl = cardRefs.current[link.from_id];
      const toEl = cardRefs.current[link.to_id];
      if (!fromEl || !toEl) continue;
      const r1 = fromEl.getBoundingClientRect();
      const r2 = toEl.getBoundingClientRect();
      coords.push({
        key: `${link.from_id}::${link.to_id}`,
        fromId: link.from_id,
        toId: link.to_id,
        x1: r1.left - bRect.left + r1.width / 2,
        y1: r1.top - bRect.top + 16,
        x2: r2.left - bRect.left + r2.width / 2,
        y2: r2.top - bRect.top + 16,
      });
    }
    setYarnCoords(coords);
  }, [draft.links]);

  useEffect(() => {
    const id = window.requestAnimationFrame(recomputeYarn);
    return () => window.cancelAnimationFrame(id);
  }, [draft.nodes, draft.links, playtestMode, recomputeYarn]);

  useEffect(() => {
    const board = boardRef.current;
    if (!board || typeof ResizeObserver === 'undefined') return;
    const ro = new ResizeObserver(() => recomputeYarn());
    ro.observe(board);
    window.addEventListener('resize', recomputeYarn);
    return () => {
      ro.disconnect();
      window.removeEventListener('resize', recomputeYarn);
    };
  }, [recomputeYarn]);

  // Keep link dropdown defaults valid
  useEffect(() => {
    if (draft.nodes.length >= 2) {
      if (!nodeMap.has(linkFromDropdown)) {
        setLinkFromDropdown(draft.nodes[0].id);
      }
      if (!nodeMap.has(linkToDropdown)) {
        setLinkToDropdown(draft.nodes[draft.nodes.length - 1].id);
      }
    } else {
      setLinkFromDropdown('');
      setLinkToDropdown('');
    }
  }, [draft.nodes, linkFromDropdown, linkToDropdown, nodeMap]);

  const loadExistingCase = (item: GoblinConspiracyCaseItem) => {
    setDraft(caseToDraft(item));
    setSlugLocked(true);
    setWiringFromId(null);
    setPlaytestMode(false);
    setPlaytestSolvedKeys([]);
    setPlaytestPickId(null);
    setPlaytestMistakes(0);
    setPlaytestFlash(null);
  };

  const handleNewBlankCase = () => {
    setDraft(createStarterDraft(cases.length + 1));
    setSlugLocked(false);
    setWiringFromId(null);
    setPlaytestMode(false);
    setPlaytestSolvedKeys([]);
    setPlaytestPickId(null);
    setPlaytestMistakes(0);
    setPlaytestFlash(null);
  };

  const handleTitleChange = (val: string) => {
    setDraft((prev) => ({
      ...prev,
      title: val,
      slug: !slugLocked && prev.id === null ? slugifyCase(val) : prev.slug,
    }));
  };

  const addNodeToColumn = (column: 0 | 1 | 2) => {
    if (draft.nodes.length >= 18) {
      onToast('Maximum 18 evidence cards allowed per conspiracy case', 'err');
      return;
    }
    const newId = nextNodeId(draft.nodes);
    const defaultLabel =
      column === 0
        ? 'New Goblin Suspect'
        : column === 1
        ? 'New Funny Trick'
        : 'New Hiding Spot';
    const defaultTag = column === 0 ? 'WHO' : column === 1 ? 'TRICK' : 'SPOT';
    setDraft((prev) => ({
      ...prev,
      nodes: [
        ...prev.nodes,
        { id: newId, column, label: defaultLabel, sublabel: 'Describe clue', tag: defaultTag },
      ],
    }));
  };

  const updateNode = (id: string, patch: Partial<GoblinPuzzleNode>) => {
    setDraft((prev) => ({
      ...prev,
      nodes: prev.nodes.map((n) => (n.id === id ? { ...n, ...patch } : n)),
    }));
  };

  const removeNode = (id: string) => {
    if (draft.nodes.length <= 4) {
      onToast('At least 4 cards are required on the conspiracy board', 'err');
      return;
    }
    setDraft((prev) => ({
      ...prev,
      nodes: prev.nodes.filter((n) => n.id !== id),
      links: prev.links.filter((l) => l.from_id !== id && l.to_id !== id),
    }));
    if (wiringFromId === id) setWiringFromId(null);
  };

  const moveNodeWithinColumn = (id: string, delta: -1 | 1) => {
    setDraft((prev) => {
      const target = prev.nodes.find((n) => n.id === id);
      if (!target) return prev;
      const sameCol = prev.nodes.filter((n) => n.column === target.column);
      const colPos = sameCol.findIndex((n) => n.id === id);
      const swapPos = colPos + delta;
      if (swapPos < 0 || swapPos >= sameCol.length) return prev;
      const neighbor = sameCol[swapPos];
      const list = [...prev.nodes];
      const idxA = list.findIndex((n) => n.id === id);
      const idxB = list.findIndex((n) => n.id === neighbor.id);
      if (idxA < 0 || idxB < 0) return prev;
      [list[idxA], list[idxB]] = [list[idxB], list[idxA]];
      return { ...prev, nodes: list };
    });
  };

  const moveNodeToColumn = (id: string, nextCol: 0 | 1 | 2) => {
    setDraft((prev) => ({
      ...prev,
      nodes: prev.nodes.map((n) => (n.id === id ? { ...n, column: nextCol } : n)),
    }));
  };

  const connectNodes = (fromId: string, toId: string) => {
    if (!fromId || !toId || fromId === toId) {
      onToast('Select two different evidence cards to wire a red-yarn link', 'err');
      return;
    }
    const exists = draft.links.some(
      (l) =>
        (l.from_id === fromId && l.to_id === toId) || (l.from_id === toId && l.to_id === fromId)
    );
    if (exists) {
      onToast('Those two evidence cards are already connected', 'err');
      return;
    }
    if (draft.links.length >= 24) {
      onToast('Maximum 24 red-yarn connections allowed per case', 'err');
      return;
    }
    setDraft((prev) => ({
      ...prev,
      links: [...prev.links, { from_id: fromId, to_id: toId }],
    }));
    setWiringFromId(null);
  };

  const removeLink = (fromId: string, toId: string) => {
    setDraft((prev) => ({
      ...prev,
      links: prev.links.filter((l) => !(l.from_id === fromId && l.to_id === toId)),
    }));
  };

  const handlePinClick = (nodeId: string) => {
    if (playtestMode) {
      handlePlaytestNodeClick(nodeId);
      return;
    }
    if (!wiringFromId) {
      setWiringFromId(nodeId);
      return;
    }
    if (wiringFromId === nodeId) {
      setWiringFromId(null);
      return;
    }
    connectNodes(wiringFromId, nodeId);
  };

  const handleDropOnColumn = (targetCol: 0 | 1 | 2) => {
    setDropColumn(null);
    if (!dragNodeId) return;
    moveNodeToColumn(dragNodeId, targetCol);
    setDragNodeId(null);
  };

  const handlePlaytestNodeClick = (nodeId: string) => {
    if (!playtestPickId) {
      setPlaytestPickId(nodeId);
      setPlaytestFlash(null);
      return;
    }
    if (playtestPickId === nodeId) {
      setPlaytestPickId(null);
      return;
    }
    const matched = draft.links.find(
      (l) =>
        (l.from_id === playtestPickId && l.to_id === nodeId) ||
        (l.from_id === nodeId && l.to_id === playtestPickId)
    );
    if (!matched) {
      setPlaytestMistakes((m) => m + 1);
      setPlaytestFlash({ msg: 'False lead. That wire is not in the solution graph.', ok: false });
      setPlaytestPickId(null);
      return;
    }
    const key = `${matched.from_id}::${matched.to_id}`;
    if (playtestSolvedKeys.includes(key)) {
      setPlaytestFlash({ msg: 'Thread already pinned.', ok: true });
      setPlaytestPickId(null);
      return;
    }
    const nextSolved = [...playtestSolvedKeys, key];
    setPlaytestSolvedKeys(nextSolved);
    setPlaytestPickId(null);
    if (nextSolved.length === draft.links.length) {
      setPlaytestFlash({ msg: 'All conspiracy threads connected. Confession unlocked!', ok: true });
    } else {
      setPlaytestFlash({
        msg: `Thread verified (${nextSolved.length}/${draft.links.length})`,
        ok: true,
      });
    }
  };

  const connectedNodeIds = useMemo(() => {
    const s = new Set<string>();
    for (const l of draft.links) {
      s.add(l.from_id);
      s.add(l.to_id);
    }
    return s;
  }, [draft.links]);

  const validationChecks = useMemo(() => {
    const issues: string[] = [];
    if (draft.title.trim().length < 3) issues.push('Case title must be at least 3 characters.');
    if (draft.codename.trim().length < 2) issues.push('Codename must be at least 2 characters.');
    if (draft.case_number.trim().length < 2) issues.push('Case number is required.');
    if (draft.id === null && !/^[a-z0-9-]+$/.test(draft.slug.trim())) {
      issues.push('Slug may only contain lowercase letters, numbers, and hyphens.');
    }
    if (draft.briefing.trim().length < 8) issues.push('Briefing needs at least 8 characters.');
    if (draft.confession_epilogue.trim().length < 8) {
      issues.push('Confession epilogue needs at least 8 characters.');
    }
    if (draft.nodes.length < 4) issues.push('Board needs at least 4 evidence cards.');
    if (draft.nodes.some((n) => n.label.trim().length === 0)) {
      issues.push('Every evidence card must have a non-empty headline.');
    }
    if (draft.links.length < 2) issues.push('Board needs at least 2 red-yarn connections.');
    return issues;
  }, [draft]);

  const decoyCount = useMemo(
    () => draft.nodes.filter((n) => !connectedNodeIds.has(n.id)).length,
    [draft.nodes, connectedNodeIds]
  );

  const handleSave = async () => {
    if (validationChecks.length > 0) {
      onToast(validationChecks[0], 'err');
      return;
    }
    setIsSaving(true);
    try {
      const normalizedNodes = draft.nodes.map((n) => ({
        id: n.id,
        column: n.column,
        label: n.label.trim(),
        sublabel: n.sublabel.trim(),
        tag: n.tag.trim(),
      }));
      const basePayload = {
        case_number: draft.case_number.trim(),
        title: draft.title.trim(),
        codename: draft.codename.trim().toUpperCase(),
        category: draft.category,
        difficulty: draft.difficulty,
        time_limit_seconds: Math.max(0, Math.min(600, Number(draft.time_limit_seconds) || 0)),
        priority: Math.max(1, Math.min(100, Number(draft.priority) || 10)),
        is_daily: draft.is_daily,
        is_active: draft.is_active,
        briefing: draft.briefing.trim(),
        confession_epilogue: draft.confession_epilogue.trim(),
        nodes: normalizedNodes,
        links: draft.links,
        distractor_hints: draft.distractor_hints.filter((h) => h.trim().length > 0),
      };

      if (draft.id === null) {
        const created = (await onCreateCase({
          slug: draft.slug.trim(),
          ...basePayload,
        })) as GoblinConspiracyCaseItem;
        if (created && typeof created.id === 'number') {
          setDraft(caseToDraft(created));
          setSlugLocked(true);
        }
      } else {
        const updated = (await onUpdateCase(draft.id, basePayload)) as GoblinConspiracyCaseItem;
        if (updated && typeof updated.id === 'number') {
          setDraft(caseToDraft(updated));
        }
      }
    } catch (err) {
      onToast(extractErrorMessage(err, 'Failed to save conspiracy case'), 'err');
    } finally {
      setIsSaving(false);
    }
  };

  const handleDeleteExisting = async (item: GoblinConspiracyCaseItem) => {
    const ok = await confirm({
      title: `Delete ${item.case_number}?`,
      message: `Remove "${item.title}" permanently? Player leaderboard scores tied to this case will also be cleared.`,
      confirmLabel: 'Delete Case',
      variant: 'danger',
    });
    if (!ok) return;
    await onDeleteCase(item.id);
    if (draft.id === item.id) {
      handleNewBlankCase();
    }
  };

  return (
    <div className="space-y-6">
      {/* Top Case Inventory Selector */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 sm:p-5 space-y-4 shadow-xs">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="space-y-0.5">
            <h2 className="text-sm font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
              <IconGoblinConspiracy className="w-4 h-4 text-rose-500" />
              Visual Conspiracy Corkboard Builder
            </h2>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Drag cards between columns, select tags via dropdowns, wire red yarn visually, and playtest live. Zero raw JSON needed.
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <AppButton
              variant="secondary"
              size="sm"
              leftIcon={<IconRefresh className="w-3.5 h-3.5" />}
              onClick={() => void onSeedDefaults()}
            >
              Seed Starter Cases
            </AppButton>
            <AppButton
              variant="primary"
              size="sm"
              leftIcon={<IconPlus className="w-3.5 h-3.5" />}
              onClick={handleNewBlankCase}
            >
              New Visual Case
            </AppButton>
          </div>
        </div>

        {/* Case Switcher Cards */}
        {cases.length > 0 && (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-3">
            {cases.map((c) => {
              const selected = draft.id === c.id;
              return (
                <div
                  key={c.id}
                  onClick={() => loadExistingCase(c)}
                  role="button"
                  tabIndex={0}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' || e.key === ' ') {
                      e.preventDefault();
                      loadExistingCase(c);
                    }
                  }}
                  className={`group rounded-xl border p-3 text-left transition-all cursor-pointer flex flex-col justify-between gap-2 ${
                    selected
                      ? 'border-rose-500/60 bg-rose-50/70 dark:bg-rose-500/10 ring-1 ring-rose-500/30'
                      : 'border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] hover:border-slate-300 dark:hover:border-white/20'
                  }`}
                >
                  <div className="flex items-start justify-between gap-2">
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="text-[10px] font-mono font-bold uppercase tracking-wider text-rose-600 dark:text-rose-400">
                          {c.case_number}
                        </span>
                        {c.is_daily && (
                          <span className="px-1.5 py-0.5 rounded bg-amber-500/15 text-amber-700 dark:text-amber-300 text-[10px] font-bold">
                            DAILY
                          </span>
                        )}
                        <span
                          className={`px-1.5 py-0.5 rounded text-[10px] font-semibold ${
                            c.is_active
                              ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                              : 'bg-slate-200 dark:bg-white/10 text-slate-500'
                          }`}
                        >
                          {c.is_active ? 'LIVE' : 'HIDDEN'}
                        </span>
                      </div>
                      <h3 className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate mt-1">
                        {c.title}
                      </h3>
                    </div>
                    {canDelete && (
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          void handleDeleteExisting(c);
                        }}
                        title="Delete Case"
                        className="p-1 rounded-lg text-slate-400 hover:text-rose-500 hover:bg-rose-500/10 transition-colors shrink-0"
                      >
                        <IconTrash className="w-3.5 h-3.5" />
                      </button>
                    )}
                  </div>
                  <div className="flex items-center justify-between text-[11px] text-slate-500 dark:text-slate-400">
                    <span>
                      {c.nodes.length} nodes | {c.links.length} wires
                    </span>
                    <span className="inline-flex items-center gap-1 text-rose-600 dark:text-rose-400 font-semibold">
                      <IconEditMinimal className="w-3 h-3" />
                      {selected ? 'Editing' : 'Load'}
                    </span>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* Main Editor Workspace */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 sm:p-6 space-y-6 shadow-xs">
        <div className="flex flex-wrap items-center justify-between gap-3 pb-4 border-b border-slate-200 dark:border-white/10">
          <div className="flex flex-wrap items-center gap-2">
            <span className="px-2.5 py-1 rounded-lg bg-rose-500/10 text-rose-600 dark:text-rose-400 text-xs font-mono font-bold">
              {draft.id === null ? 'NEW DRAFT CASE' : `EDITING #${draft.id}`}
            </span>
            <span className="text-xs text-slate-500 dark:text-slate-400">
              {draft.nodes.length}/18 cards | {draft.links.length}/24 red-yarn connections | {decoyCount} unconnected decoy card(s)
            </span>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <AppButton
              variant={playtestMode ? 'secondary' : 'subtle'}
              size="sm"
              leftIcon={playtestMode ? <IconEditMinimal className="w-3.5 h-3.5" /> : <IconPlay className="w-3.5 h-3.5" />}
              onClick={() => {
                setPlaytestMode((p) => !p);
                setWiringFromId(null);
                setPlaytestPickId(null);
                setPlaytestSolvedKeys([]);
                setPlaytestMistakes(0);
                setPlaytestFlash(null);
              }}
            >
              {playtestMode ? 'Back to Builder' : 'Playtest Puzzle'}
            </AppButton>
            <AppButton
              variant="primary"
              size="sm"
              isLoading={isSaving}
              leftIcon={!isSaving ? <IconSave className="w-3.5 h-3.5" /> : undefined}
              onClick={() => void handleSave()}
            >
              {draft.id === null ? 'Publish New Case' : 'Save Case Changes'}
            </AppButton>
          </div>
        </div>

        {/* Metadata Controls Grid */}
        <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
          <div>
            <label htmlFor="conspiracy-case-title" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Case Title
            </label>
            <input
              id="conspiracy-case-title"
              value={draft.title}
              onChange={(e) => handleTitleChange(e.target.value)}
              placeholder="Operation Frame-Budget Phantom"
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
            />
          </div>

          <div>
            <label htmlFor="conspiracy-case-number" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Case Number
            </label>
            <input
              id="conspiracy-case-number"
              value={draft.case_number}
              onChange={(e) => setDraft((prev) => ({ ...prev, case_number: e.target.value }))}
              placeholder="CASE-004"
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm font-mono text-slate-900 dark:text-slate-100"
            />
          </div>

          <div>
            <label htmlFor="conspiracy-case-slug" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              URL Slug {draft.id !== null ? '(Locked)' : ''}
            </label>
            <input
              id="conspiracy-case-slug"
              value={draft.slug}
              disabled={draft.id !== null}
              onChange={(e) => {
                setSlugLocked(true);
                setDraft((prev) => ({ ...prev, slug: slugifyCase(e.target.value) }));
              }}
              placeholder="goblin-case-004"
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm font-mono text-slate-900 dark:text-slate-100 disabled:opacity-60"
            />
          </div>

          <div>
            <label htmlFor="conspiracy-case-codename" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Codename
            </label>
            <input
              id="conspiracy-case-codename"
              value={draft.codename}
              onChange={(e) => setDraft((prev) => ({ ...prev, codename: e.target.value }))}
              placeholder="INKWELL"
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm font-mono uppercase text-slate-900 dark:text-slate-100"
            />
          </div>

          <div>
            <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Department Category
            </label>
            <CustomSelect
              value={draft.category}
              onChange={(val) => setDraft((prev) => ({ ...prev, category: val }))}
              options={CATEGORY_OPTIONS}
              ariaLabel="Department category"
            />
          </div>

          <div>
            <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Difficulty Tier
            </label>
            <CustomSelect
              value={draft.difficulty}
              onChange={(val) =>
                setDraft((prev) => ({
                  ...prev,
                  difficulty: val === 'agent' || val === 'mastermind' ? val : 'recruit',
                }))
              }
              options={DIFFICULTY_OPTIONS}
              ariaLabel="Difficulty tier"
            />
          </div>

          <div>
            <label className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Time Limit Preset
            </label>
            <CustomSelect
              value={String(draft.time_limit_seconds)}
              onChange={(val) =>
                setDraft((prev) => ({ ...prev, time_limit_seconds: Number(val) || 0 }))
              }
              options={TIME_LIMIT_OPTIONS}
              ariaLabel="Time limit"
            />
          </div>

          <div>
            <label htmlFor="conspiracy-sort-priority" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Sort Priority (Lower Appears First)
            </label>
            <input
              id="conspiracy-sort-priority"
              type="number"
              min={1}
              max={100}
              value={draft.priority}
              onChange={(e) =>
                setDraft((prev) => ({
                  ...prev,
                  priority: Math.max(1, Math.min(100, Number(e.target.value) || 10)),
                }))
              }
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-sm text-slate-900 dark:text-slate-100"
            />
          </div>

          <div className="flex flex-wrap items-end gap-4 pb-1">
            <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
              <input
                type="checkbox"
                checked={draft.is_daily}
                onChange={(e) => setDraft((prev) => ({ ...prev, is_daily: e.target.checked }))}
                className="rounded border-slate-300 text-rose-600 focus:ring-rose-500"
              />
              Feature as Daily Case
            </label>
            <label className="inline-flex items-center gap-2 text-xs font-semibold text-slate-700 dark:text-slate-200 cursor-pointer">
              <input
                type="checkbox"
                checked={draft.is_active}
                onChange={(e) => setDraft((prev) => ({ ...prev, is_active: e.target.checked }))}
                className="rounded border-slate-300 text-emerald-600 focus:ring-emerald-500"
              />
              Active for Users
            </label>
          </div>
        </div>

        {/* Briefing & Confession Copy */}
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
          <div>
            <label htmlFor="conspiracy-briefing" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Briefing / Mystery Prompt (Shown Above Game Board)
            </label>
            <textarea
              id="conspiracy-briefing"
              rows={3}
              value={draft.briefing}
              onChange={(e) => setDraft((prev) => ({ ...prev, briefing: e.target.value }))}
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs leading-relaxed text-slate-900 dark:text-slate-100"
            />
          </div>
          <div>
            <label htmlFor="conspiracy-epilogue" className="block text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1.5">
              Ending Reveal / Funny Confession (Unlocked Upon Solving)
            </label>
            <textarea
              id="conspiracy-epilogue"
              rows={3}
              value={draft.confession_epilogue}
              onChange={(e) => setDraft((prev) => ({ ...prev, confession_epilogue: e.target.value }))}
              className="w-full px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs leading-relaxed text-slate-900 dark:text-slate-100"
            />
          </div>
        </div>

        {/* Playtest Banner OR Dropdown Red-Yarn Wiring Bar */}
        {playtestMode ? (
          <div className="rounded-xl border border-rose-500/30 bg-rose-500/[0.06] p-4 flex flex-wrap items-center justify-between gap-3">
            <div className="space-y-0.5">
              <div className="text-xs font-bold text-rose-700 dark:text-rose-300 flex items-center gap-2">
                <IconPlay className="w-3.5 h-3.5" />
                Live Playtest Simulation ({playtestSolvedKeys.length}/{draft.links.length} solved | Mistakes: {playtestMistakes})
              </div>
              <p className="text-xs text-slate-600 dark:text-slate-300">
                {playtestFlash
                  ? playtestFlash.msg
                  : playtestPickId
                  ? `Selected "${nodeMap.get(playtestPickId)?.label ?? playtestPickId}". Now click its matching partner card.`
                  : 'Click any two evidence cards below to test your conspiracy links just like a player.'}
              </p>
            </div>
            <AppButton
              variant="secondary"
              size="sm"
              leftIcon={<IconRefresh className="w-3.5 h-3.5" />}
              onClick={() => {
                setPlaytestSolvedKeys([]);
                setPlaytestPickId(null);
                setPlaytestMistakes(0);
                setPlaytestFlash(null);
              }}
            >
              Reset Test Run
            </AppButton>
          </div>
        ) : (
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/80 dark:bg-[#0e1422] p-3.5 flex flex-wrap items-end gap-3">
            <div className="flex-1 min-w-[180px]">
              <label className="block text-[10px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1">
                Wire From Card (Dropdown)
              </label>
              <CustomSelect
                size="sm"
                value={linkFromDropdown}
                onChange={setLinkFromDropdown}
                options={draft.nodes.map((n) => ({
                  value: n.id,
                  label: `[Col ${n.column + 1}] ${n.label || n.id}`,
                }))}
                ariaLabel="Source card"
              />
            </div>
            <div className="flex-1 min-w-[180px]">
              <label className="block text-[10px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400 mb-1">
                To Target Card (Dropdown)
              </label>
              <CustomSelect
                size="sm"
                value={linkToDropdown}
                onChange={setLinkToDropdown}
                options={draft.nodes.map((n) => ({
                  value: n.id,
                  label: `[Col ${n.column + 1}] ${n.label || n.id}`,
                }))}
                ariaLabel="Target card"
              />
            </div>
            <AppButton
              variant="secondary"
              size="sm"
              leftIcon={<IconLink className="w-3.5 h-3.5 text-rose-500" />}
              onClick={() => connectNodes(linkFromDropdown, linkToDropdown)}
            >
              Connect Red Yarn
            </AppButton>
            {wiringFromId && (
              <span className="text-xs font-semibold text-rose-600 dark:text-rose-400 flex items-center gap-1.5">
                Click target card on board to connect from &ldquo;{nodeMap.get(wiringFromId)?.label}&rdquo;
                <button
                  type="button"
                  onClick={() => setWiringFromId(null)}
                  className="underline text-slate-500 hover:text-slate-800 dark:hover:text-slate-200"
                >
                  Cancel
                </button>
              </span>
            )}
          </div>
        )}

        {/* Interactive 3-Column Corkboard + SVG Bezier Red Yarn */}
        <div
          ref={boardRef}
          className="relative rounded-2xl border border-amber-900/20 dark:border-amber-500/20 bg-gradient-to-br from-amber-50/80 via-stone-50 to-orange-50/40 dark:from-[#1b1612] dark:via-[#141720] dark:to-[#181214] p-4 sm:p-5 overflow-hidden"
        >
          {/* Red-Yarn SVG Overlay */}
          <svg className="pointer-events-none absolute inset-0 w-full h-full z-10">
            {yarnCoords.map((line) => {
              const isSolved = playtestSolvedKeys.includes(line.key);
              const isHighlighted = hoveredLinkKey === line.key;
              if (playtestMode && !isSolved) return null;
              const midX = (line.x1 + line.x2) / 2;
              const sag = Math.min(44, Math.abs(line.x2 - line.x1) * 0.16 + 18);
              const midY = (line.y1 + line.y2) / 2 + sag;
              const d = `M ${line.x1} ${line.y1} Q ${midX} ${midY} ${line.x2} ${line.y2}`;
              return (
                <g key={line.key}>
                  <path
                    d={d}
                    fill="none"
                    stroke={isSolved ? '#10b981' : '#e11d48'}
                    strokeWidth={isHighlighted ? 3.5 : 2.25}
                    strokeOpacity={isHighlighted ? 1 : 0.72}
                    strokeDasharray={isHighlighted ? undefined : '0'}
                  />
                  <circle cx={line.x1} cy={line.y1} r={4} fill="#e11d48" />
                  <circle cx={line.x2} cy={line.y2} r={4} fill="#e11d48" />
                </g>
              );
            })}
          </svg>

          <div className="relative z-20 grid grid-cols-1 lg:grid-cols-3 gap-4">
            {COLUMN_META.map((colMeta) => {
              const colNodes = draft.nodes.filter((n) => n.column === colMeta.index);
              const isDroppingHere = dropColumn === colMeta.index;
              return (
                <div
                  key={colMeta.index}
                  onDragOver={(e) => {
                    if (playtestMode) return;
                    e.preventDefault();
                    setDropColumn(colMeta.index);
                  }}
                  onDragLeave={() => {
                    if (dropColumn === colMeta.index) setDropColumn(null);
                  }}
                  onDrop={(e) => {
                    if (playtestMode) return;
                    e.preventDefault();
                    handleDropOnColumn(colMeta.index);
                  }}
                  className={`rounded-xl border p-3 space-y-3 min-h-[260px] transition-colors ${
                    isDroppingHere
                      ? 'border-rose-500 bg-rose-500/[0.08]'
                      : 'border-slate-300/70 dark:border-white/10 bg-white/75 dark:bg-[#0f1524]/85 backdrop-blur-xs'
                  }`}
                >
                  <div className="flex items-start justify-between gap-2 pb-2 border-b border-slate-200/80 dark:border-white/10">
                    <div>
                      <span className={`inline-flex px-2 py-0.5 rounded border text-[10px] font-bold ${colMeta.badgeClass}`}>
                        {colMeta.title}
                      </span>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                        {colMeta.subtitle}
                      </p>
                    </div>
                    {!playtestMode && (
                      <AppButton
                        variant="secondary"
                        size="sm"
                        leftIcon={<IconPlus className="w-3 h-3" />}
                        onClick={() => addNodeToColumn(colMeta.index)}
                      >
                        Card
                      </AppButton>
                    )}
                  </div>

                  <div className="space-y-2.5">
                    {colNodes.map((node, idxInCol) => {
                      const isWireSource = wiringFromId === node.id;
                      const isPlayPick = playtestPickId === node.id;
                      const linkCount = draft.links.filter(
                        (l) => l.from_id === node.id || l.to_id === node.id
                      ).length;

                      return (
                        <div
                          key={node.id}
                          ref={(el) => {
                            cardRefs.current[node.id] = el;
                          }}
                          draggable={!playtestMode}
                          onDragStart={() => setDragNodeId(node.id)}
                          onDragEnd={() => {
                            setDragNodeId(null);
                            setDropColumn(null);
                          }}
                          className={`rounded-xl border p-3 space-y-2 transition-all ${
                            playtestMode ? 'hover:border-rose-400/60' : ''
                          } ${
                            isWireSource || isPlayPick
                              ? 'border-rose-500 ring-2 ring-rose-500/35 bg-rose-50/90 dark:bg-rose-950/40 shadow-sm'
                              : 'border-slate-200 dark:border-white/12 bg-white dark:bg-[#141c2e] shadow-xs'
                          }`}
                        >
                          {/* Pin + Header Controls */}
                          <div className="flex items-center justify-between gap-1.5">
                            <div className="flex items-center gap-1.5 min-w-0">
                              {!playtestMode && (
                                <span
                                  title="Drag card to another column"
                                  className="text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 cursor-grab active:cursor-grabbing"
                                >
                                  <IconGripVertical className="w-3.5 h-3.5" />
                                </span>
                              )}
                              <button
                                type="button"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  handlePinClick(node.id);
                                }}
                                title={
                                  playtestMode
                                    ? 'Select card for red-yarn test'
                                    : wiringFromId
                                    ? 'Connect red yarn to this card'
                                    : 'Start wiring red yarn from this card'
                                }
                                className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-bold border transition-colors ${
                                  isWireSource || isPlayPick
                                    ? 'bg-rose-600 text-white border-rose-600'
                                    : wiringFromId
                                    ? 'bg-rose-500/15 text-rose-700 dark:text-rose-300 border-rose-500/40 hover:bg-rose-600 hover:text-white'
                                    : 'bg-slate-100 dark:bg-white/[0.06] text-slate-600 dark:text-slate-300 border-slate-200 dark:border-white/10 hover:border-rose-400'
                                }`}
                              >
                                <IconLink className="w-3 h-3" />
                                {playtestMode
                                  ? isPlayPick
                                    ? 'Selected'
                                    : 'Pin Yarn'
                                  : isWireSource
                                  ? 'Pick Partner'
                                  : wiringFromId
                                  ? 'Link Here'
                                  : `Wire (${linkCount})`}
                              </button>
                            </div>

                            {!playtestMode && (
                              <div className="flex items-center gap-0.5">
                                <button
                                  type="button"
                                  disabled={idxInCol === 0}
                                  onClick={() => moveNodeWithinColumn(node.id, -1)}
                                  title="Move Up"
                                  className="p-1 rounded text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 disabled:opacity-30"
                                >
                                  <IconArrowUp className="w-3 h-3" />
                                </button>
                                <button
                                  type="button"
                                  disabled={idxInCol === colNodes.length - 1}
                                  onClick={() => moveNodeWithinColumn(node.id, 1)}
                                  title="Move Down"
                                  className="p-1 rounded text-slate-400 hover:text-slate-700 dark:hover:text-slate-200 disabled:opacity-30"
                                >
                                  <IconArrowDown className="w-3 h-3" />
                                </button>
                                <button
                                  type="button"
                                  onClick={() => removeNode(node.id)}
                                  title="Remove Evidence Card"
                                  className="p-1 rounded text-slate-400 hover:text-rose-500"
                                >
                                  <IconTrash className="w-3 h-3" />
                                </button>
                              </div>
                            )}
                          </div>

                          {playtestMode ? (
                            <div className="space-y-1">
                              <div className="flex items-center justify-between gap-2">
                                <span className="text-[10px] font-bold uppercase tracking-wider px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/10 text-slate-600 dark:text-slate-300">
                                  {node.tag || 'Clue'}
                                </span>
                              </div>
                              <div className="text-xs font-bold text-slate-900 dark:text-slate-100">
                                {node.label}
                              </div>
                              {node.sublabel && (
                                <div className="text-[11px] text-slate-500 dark:text-slate-400">
                                  {node.sublabel}
                                </div>
                              )}
                            </div>
                          ) : (
                            <div className="space-y-2">
                              <input
                                aria-label="Evidence card headline"
                                value={node.label}
                                onChange={(e) => updateNode(node.id, { label: e.target.value })}
                                placeholder="Card headline"
                                className="w-full px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs font-semibold text-slate-900 dark:text-slate-100"
                              />
                              <input
                                aria-label="Evidence card forensic subtext"
                                value={node.sublabel}
                                onChange={(e) => updateNode(node.id, { sublabel: e.target.value })}
                                placeholder="Subtext or forensic clue"
                                className="w-full px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-[11px] text-slate-700 dark:text-slate-300"
                              />
                              <div className="grid grid-cols-2 gap-2">
                                <CustomSelect
                                  size="sm"
                                  value={
                                    TAG_OPTIONS.some((t) => t.value === node.tag) ? node.tag : 'Suspect'
                                  }
                                  onChange={(val) => updateNode(node.id, { tag: val })}
                                  options={TAG_OPTIONS}
                                  ariaLabel="Card tag"
                                />
                                <CustomSelect
                                  size="sm"
                                  value={String(node.column)}
                                  onChange={(val) =>
                                    moveNodeToColumn(
                                      node.id,
                                      val === '0' ? 0 : val === '1' ? 1 : 2
                                    )
                                  }
                                  options={[
                                    { value: '0', label: 'Col 1' },
                                    { value: '1', label: 'Col 2' },
                                    { value: '2', label: 'Col 3' },
                                  ]}
                                  ariaLabel="Move card column"
                                />
                              </div>
                            </div>
                          )}
                        </div>
                      );
                    })}

                    {colNodes.length === 0 && (
                      <div className="rounded-xl border border-dashed border-slate-300 dark:border-white/15 p-6 text-center text-xs text-slate-400">
                        Drag a card here or click &ldquo;+ Card&rdquo; above.
                      </div>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* Active Red-Yarn Links Chip List */}
        <div className="space-y-2">
          <h3 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
            Active Red-Yarn Solution Links ({draft.links.length})
          </h3>
          {draft.links.length === 0 ? (
            <p className="text-xs text-slate-500">
              No red-yarn connections yet. Use the dropdown above or click &ldquo;Wire&rdquo; on two cards.
            </p>
          ) : (
            <div className="flex flex-wrap gap-2">
              {draft.links.map((link) => {
                const key = `${link.from_id}::${link.to_id}`;
                const fromLabel = nodeMap.get(link.from_id)?.label || link.from_id;
                const toLabel = nodeMap.get(link.to_id)?.label || link.to_id;
                return (
                  <div
                    key={key}
                    onMouseEnter={() => setHoveredLinkKey(key)}
                    onMouseLeave={() => setHoveredLinkKey(null)}
                    className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full border border-rose-500/30 bg-rose-500/[0.07] text-xs text-slate-800 dark:text-slate-100"
                  >
                    <span className="font-semibold truncate max-w-[160px]">{fromLabel}</span>
                    <span className="text-rose-500 font-mono">-&gt;</span>
                    <span className="font-semibold truncate max-w-[160px]">{toLabel}</span>
                    <button
                      type="button"
                      onClick={() => removeLink(link.from_id, link.to_id)}
                      title="Remove link"
                      className="p-0.5 rounded-full text-slate-400 hover:text-rose-600 dark:hover:text-rose-400"
                    >
                      <IconX className="w-3 h-3" />
                    </button>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* Distractor / Decoy Hints */}
        <div className="space-y-2.5 pt-2 border-t border-slate-200 dark:border-white/10">
          <h3 className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
            Distractor Hints &amp; Red Herrings ({draft.distractor_hints.length}/12)
          </h3>
          <div className="flex flex-wrap gap-2">
            <input
              aria-label="Add investigative decoy hint"
              value={newHintText}
              onChange={(e) => setNewHintText(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' && newHintText.trim() && draft.distractor_hints.length < 12) {
                  e.preventDefault();
                  setDraft((prev) => ({
                    ...prev,
                    distractor_hints: [...prev.distractor_hints, newHintText.trim()],
                  }));
                  setNewHintText('');
                }
              }}
              placeholder="Add an investigative decoy hint for players..."
              className="flex-1 min-w-[240px] px-3 py-2 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-[#0b101b] text-xs text-slate-900 dark:text-slate-100"
            />
            <AppButton
              variant="secondary"
              size="sm"
              leftIcon={<IconPlus className="w-3.5 h-3.5" />}
              disabled={!newHintText.trim() || draft.distractor_hints.length >= 12}
              onClick={() => {
                if (!newHintText.trim()) return;
                setDraft((prev) => ({
                  ...prev,
                  distractor_hints: [...prev.distractor_hints, newHintText.trim()],
                }));
                setNewHintText('');
              }}
            >
              Add Hint
            </AppButton>
          </div>
          {draft.distractor_hints.length > 0 && (
            <div className="flex flex-wrap gap-2">
              {draft.distractor_hints.map((hint, idx) => (
                <div
                  key={`${hint}-${idx}`}
                  className="inline-flex items-center gap-2 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-xs text-slate-700 dark:text-slate-200"
                >
                  <span>{hint}</span>
                  <button
                    type="button"
                    aria-label={`Remove distractor hint ${hint}`}
                    onClick={() =>
                      setDraft((prev) => ({
                        ...prev,
                        distractor_hints: prev.distractor_hints.filter((_, i) => i !== idx),
                      }))
                    }
                    className="text-slate-400 hover:text-rose-500"
                  >
                    <IconX className="w-3 h-3" />
                  </button>
                </div>
              ))}
            </div>
          )}
        </div>

        {/* Plain-English Validation Status Bar */}
        <div
          className={`rounded-xl border px-4 py-3 flex flex-wrap items-center justify-between gap-3 text-xs ${
            validationChecks.length === 0
              ? 'border-emerald-500/30 bg-emerald-500/[0.06] text-emerald-700 dark:text-emerald-300'
              : 'border-amber-500/30 bg-amber-500/[0.06] text-amber-700 dark:text-amber-300'
          }`}
        >
          <div className="flex items-center gap-2">
            {validationChecks.length === 0 ? (
              <>
                <IconCheckCircle className="w-4 h-4 shrink-0" />
                <span className="font-semibold">
                  Case board passes all validation checks ({draft.nodes.length} cards, {draft.links.length} red-yarn links). Ready to publish.
                </span>
              </>
            ) : (
              <>
                <IconAlertTriangle className="w-4 h-4 shrink-0" />
                <span className="font-semibold">{validationChecks[0]}</span>
              </>
            )}
          </div>
          {validationChecks.length === 0 && (
            <span className="inline-flex items-center gap-1 font-mono text-[11px]">
              <IconCheck className="w-3.5 h-3.5" /> Valid Graph
            </span>
          )}
        </div>
      </div>
    </div>
  );
};
