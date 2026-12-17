import React, { useState } from 'react';
import {
  IconAlertCircle,
  IconCheck,
  IconCopy,
  IconExternalLink,
  IconEyeOff,
} from '../MinimalistIcons';
import { BlockDocument, BlockNode, ViewportMode, normalizeToBlockDocument } from '../../types/blockEditor';
import { sanitizeSafeUrl as sanitizeUrlSafe } from '../../lib/urlSafety';
import { copyTextToClipboard } from '../../lib/clipboard';

interface ArticleViewerProps {
  documentOrBlocks: BlockDocument | any[];
  title?: string;
  coverImageUrl?: string | null;
  categoryTag?: string;
  sourceName?: string | null;
  publishedAt?: string;
  readMinutes?: number;
  authorName?: string;
  accent?: string;
  fontStyle?: string;
  viewportMode?: ViewportMode;
}

const sanitizeSafeUrl = (raw?: string | null): string => {
  return sanitizeUrlSafe(raw) ?? (raw?.trim().startsWith('/') && !raw?.trim().startsWith('//') ? raw.trim() : '#');
};

export const ArticleViewer: React.FC<ArticleViewerProps> = ({
  documentOrBlocks,
  title,
  coverImageUrl,
  categoryTag = 'Editorial',
  sourceName = 'AniTrack Editorial',
  publishedAt,
  readMinutes = 3,
  authorName,
  accent = 'orange',
  fontStyle = 'sans',
  viewportMode = 'desktop',
}) => {
  const [revealedSpoilers, setRevealedSpoilers] = useState<Record<string, boolean>>({});
  const [copiedCodeKey, setCopiedCodeKey] = useState<string | null>(null);

  const doc: BlockDocument = normalizeToBlockDocument(documentOrBlocks);

  const handleCopyCode = (text: string, key: string) => {
    void copyTextToClipboard(text, {
      onSuccess: () => {
        setCopiedCodeKey(key);
        setTimeout(() => setCopiedCodeKey(null), 2000);
      },
    });
  };

  const renderInlineMarkdown = (text: string, prefixKey: string): React.ReactNode => {
    if (!text) return null;
    const pattern = /(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`|\|\|[^|]+\|\||\[[^\]]+\]\(https?:\/\/[^\s)]+\))/g;
    const parts = text.split(pattern);

    return parts.map((part, i) => {
      const key = `${prefixKey}_${i}`;
      if (part.startsWith('**') && part.endsWith('**') && part.length > 4) {
        return <strong key={key} className="font-bold">{part.slice(2, -2)}</strong>;
      }
      if (part.startsWith('*') && part.endsWith('*') && part.length > 2) {
        return <em key={key} className="italic">{part.slice(1, -1)}</em>;
      }
      if (part.startsWith('`') && part.endsWith('`') && part.length > 2) {
        return (
          <code
            key={key}
            className="rounded bg-slate-200/80 dark:bg-white/10 px-1 py-0.5 font-mono text-[12px] text-orange-600 dark:text-orange-400"
          >
            {part.slice(1, -1)}
          </code>
        );
      }
      if (part.startsWith('||') && part.endsWith('||') && part.length > 4) {
        const isOpen = Boolean(revealedSpoilers[key]);
        return (
          <button
            key={key}
            type="button"
            onClick={() => setRevealedSpoilers((prev) => ({ ...prev, [key]: !prev[key] }))}
            title={isOpen ? 'Click to hide spoiler' : 'Click to reveal spoiler'}
            className={`rounded px-1.5 py-0.5 text-xs font-medium transition cursor-pointer select-none inline-block ${
              isOpen
                ? 'bg-amber-500/20 text-amber-900 dark:text-amber-200'
                : 'bg-slate-800 text-slate-800 dark:bg-slate-200 dark:text-slate-200 hover:opacity-80'
            }`}
          >
            {part.slice(2, -2)}
          </button>
        );
      }
      const linkMatch = part.match(/^\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)$/);
      if (linkMatch) {
        return (
          <a
            key={key}
            href={sanitizeSafeUrl(linkMatch[2])}
            target="_blank"
            rel="noopener noreferrer"
            className="text-orange-500 underline underline-offset-2 hover:text-orange-600 dark:hover:text-orange-400"
          >
            {linkMatch[1]}
          </a>
        );
      }
      return <React.Fragment key={key}>{part}</React.Fragment>;
    });
  };

  const renderNode = (nodeId: string): React.ReactNode => {
    const node: BlockNode | undefined = doc.blocks[nodeId];
    if (!node) return null;

    // Check responsive visibility
    if (viewportMode === 'mobile' && node.responsive?.hideOnMobile) {
      return null;
    }
    if (viewportMode === 'desktop' && node.responsive?.hideOnDesktop) {
      return null;
    }

    switch (node.type) {
      case 'paragraph': {
        const align = node.attributes?.align || 'left';
        const alignClass =
          align === 'center'
            ? 'text-center'
            : align === 'right'
            ? 'text-right'
            : align === 'justify'
            ? 'text-justify'
            : 'text-left';

        return (
          <p
            key={node.id}
            className={`text-base leading-relaxed text-slate-700 dark:text-slate-300 my-4 ${alignClass}`}
          >
            {renderInlineMarkdown(node.content || '', node.id)}
          </p>
        );
      }

      case 'heading': {
        const level = node.attributes?.level || 2;
        const align = node.attributes?.align || 'left';
        const alignClass =
          align === 'center' ? 'text-center' : align === 'right' ? 'text-right' : 'text-left';

        const Tag = `h${Math.min(6, Math.max(1, level))}` as keyof JSX.IntrinsicElements;
        const sizeClasses: Record<number, string> = {
          1: 'text-3xl md:text-4xl font-extrabold tracking-tight mt-8 mb-4 text-slate-900 dark:text-white',
          2: 'text-2xl md:text-3xl font-bold tracking-tight mt-7 mb-3 text-slate-900 dark:text-white',
          3: 'text-xl md:text-2xl font-bold mt-6 mb-2.5 text-slate-900 dark:text-white',
          4: 'text-lg md:text-xl font-semibold mt-5 mb-2 text-slate-800 dark:text-slate-100',
          5: 'text-base font-semibold mt-4 mb-2 text-slate-800 dark:text-slate-100',
          6: 'text-sm font-semibold uppercase tracking-wider mt-4 mb-1 text-slate-500',
        };

        return (
          <Tag key={node.id} className={`${sizeClasses[level]} ${alignClass}`}>
            {node.content}
          </Tag>
        );
      }

      case 'quote': {
        return (
          <figure
            key={node.id}
            className="my-6 border-l-4 border-orange-500 pl-5 py-2 bg-orange-500/[0.04] rounded-r-2xl"
          >
            <blockquote className="italic text-lg md:text-xl text-slate-800 dark:text-slate-100 leading-snug">
              &ldquo;{node.content}&rdquo;
            </blockquote>
            {node.attributes?.citation && (
              <figcaption className="text-xs font-semibold text-slate-500 dark:text-slate-400 mt-2">
                — {node.attributes.citation}
              </figcaption>
            )}
          </figure>
        );
      }

      case 'callout': {
        const tone = node.attributes?.tone || 'info';
        const toneStyles: Record<string, string> = {
          info: 'bg-blue-500/10 border-blue-500 text-blue-950 dark:text-blue-100',
          warning: 'bg-amber-500/10 border-amber-500 text-amber-950 dark:text-amber-100',
          success: 'bg-emerald-500/10 border-emerald-500 text-emerald-950 dark:text-emerald-100',
          alert: 'bg-rose-500/10 border-rose-500 text-rose-950 dark:text-rose-100',
        };

        return (
          <aside
            key={node.id}
            className={`my-5 p-4 rounded-xl border-l-4 ${
              toneStyles[tone] || toneStyles.info
            } shadow-sm`}
          >
            {node.attributes?.title && (
              <div className="flex items-center gap-2 font-bold text-sm mb-1">
                <IconAlertCircle className="w-4 h-4 shrink-0" />
                <span>{node.attributes.title}</span>
              </div>
            )}
            <p className="text-sm leading-relaxed opacity-95">
              {renderInlineMarkdown(node.content || '', node.id)}
            </p>
          </aside>
        );
      }

      case 'code_block': {
        const codeText = node.content || '';
        const lang = node.attributes?.language || 'code';
        return (
          <div
            key={node.id}
            className="my-5 rounded-2xl overflow-hidden border border-slate-700/80 bg-slate-950 text-slate-100 font-mono text-xs shadow-lg"
          >
            <div className="flex items-center justify-between px-4 py-2 bg-slate-900 border-b border-slate-800">
              <span className="text-[11px] font-semibold text-slate-400 uppercase tracking-wider">
                {lang}
              </span>
              <button
                type="button"
                onClick={() => handleCopyCode(codeText, node.id)}
                className="p-1 hover:bg-slate-800 rounded transition text-slate-400 hover:text-white flex items-center gap-1 text-[11px]"
              >
                {copiedCodeKey === node.id ? (
                  <>
                    <IconCheck className="w-3.5 h-3.5 text-emerald-400" />
                    <span className="text-emerald-400">Copied</span>
                  </>
                ) : (
                  <>
                    <IconCopy className="w-3.5 h-3.5" />
                    <span>Copy</span>
                  </>
                )}
              </button>
            </div>
            <pre className="p-4 overflow-x-auto text-emerald-400 leading-relaxed font-mono">
              <code>{codeText}</code>
            </pre>
          </div>
        );
      }

      case 'list': {
        const isOrdered = node.attributes?.listStyle === 'ordered';
        const isChecklist = node.attributes?.listStyle === 'checklist';
        const lines = (node.content || '').split('\n').filter((l) => l.trim().length > 0);

        if (isOrdered) {
          return (
            <ol key={node.id} className="list-decimal list-inside space-y-1 my-4 text-slate-700 dark:text-slate-300">
              {lines.map((line, idx) => (
                <li key={idx} className="leading-relaxed">
                  {renderInlineMarkdown(line, `${node.id}_${idx}`)}
                </li>
              ))}
            </ol>
          );
        }

        return (
          <ul key={node.id} className="list-disc list-inside space-y-1 my-4 text-slate-700 dark:text-slate-300">
            {lines.map((line, idx) => (
              <li key={idx} className="leading-relaxed">
                {renderInlineMarkdown(line, `${node.id}_${idx}`)}
              </li>
            ))}
          </ul>
        );
      }

      case 'spoiler': {
        const isOpen = Boolean(revealedSpoilers[node.id]);
        return (
          <div
            key={node.id}
            className="my-5 p-4 rounded-2xl border border-amber-500/30 bg-amber-500/5 transition"
          >
            <div className="flex items-center justify-between mb-2">
              <div className="flex items-center gap-2 text-xs font-bold text-amber-600 dark:text-amber-400">
                <IconEyeOff className="w-4 h-4" />
                <span>{node.attributes?.warning || 'Plot Spoiler Protection'}</span>
              </div>
              <button
                type="button"
                onClick={() =>
                  setRevealedSpoilers((prev) => ({ ...prev, [node.id]: !prev[node.id] }))
                }
                className="text-xs font-semibold px-2.5 py-1 rounded-lg bg-amber-500/10 text-amber-600 dark:text-amber-400 hover:bg-amber-500/20 transition"
              >
                {isOpen ? 'Hide Spoilers' : 'Reveal Spoilers'}
              </button>
            </div>

            {isOpen ? (
              <div className="text-sm text-slate-800 dark:text-slate-200 leading-relaxed pt-2 border-t border-amber-500/20">
                {renderInlineMarkdown(node.content || '', node.id)}
              </div>
            ) : (
              <button
                type="button"
                onClick={() =>
                  setRevealedSpoilers((prev) => ({ ...prev, [node.id]: true }))
                }
                className="w-full py-6 rounded-xl bg-slate-900/10 dark:bg-white/5 border border-dashed border-amber-500/30 text-center cursor-pointer select-none text-xs text-amber-700 dark:text-amber-300 font-medium hover:bg-amber-500/10 transition"
              >
                Click to reveal hidden spoiler section
              </button>
            )}
          </div>
        );
      }

      case 'divider': {
        return (
          <hr
            key={node.id}
            className="my-8 border-t border-slate-200 dark:border-white/10"
          />
        );
      }

      case 'spacer': {
        const height = node.attributes?.heightPx || 32;
        return <div key={node.id} style={{ height: `${height}px` }} />;
      }

      case 'image': {
        const rawUrl = node.attributes?.url;
        const safeImgUrl = sanitizeSafeUrl(rawUrl);
        if (!rawUrl || safeImgUrl === '#') return null;

        return (
          <figure key={node.id} className="my-6">
            <div className="rounded-2xl overflow-hidden border border-slate-200 dark:border-white/10 bg-slate-950 shadow-md">
              <img
                src={safeImgUrl}
                alt={node.attributes?.alt || node.attributes?.caption || title || 'Post image'}
                loading="lazy"
                className="w-full h-auto max-h-[600px] object-contain mx-auto"
              />
            </div>
            {node.attributes?.caption && (
              <figcaption className="text-center text-xs text-slate-500 dark:text-slate-400 mt-2 italic">
                {node.attributes.caption}
              </figcaption>
            )}
          </figure>
        );
      }

      case 'youtube': {
        const rawVideoId = String(node.attributes?.video_id ?? '').trim();
        if (!/^[A-Za-z0-9_-]{6,32}$/.test(rawVideoId)) return null;

        return (
          <div key={node.id} className="my-6">
            <div className="relative aspect-video rounded-2xl overflow-hidden border border-slate-800 bg-black shadow-lg">
              <iframe
                title="Embedded YouTube Video"
                src={`https://www.youtube.com/embed/${encodeURIComponent(rawVideoId)}?rel=0`}
                allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
                allowFullScreen
                className="w-full h-full border-none"
              />
            </div>
            {node.attributes?.caption && (
              <p className="text-center text-xs text-slate-500 dark:text-slate-400 mt-2 italic">
                {node.attributes.caption}
              </p>
            )}
          </div>
        );
      }

      case 'rating_card': {
        const scores = node.attributes?.scores || {};
        const scoreEntries = Object.entries(scores) as [string, number][];

        return (
          <div
            key={node.id}
            className="my-7 p-6 rounded-3xl border border-slate-200/90 dark:border-white/10 bg-gradient-to-br from-slate-50 to-orange-500/[0.04] dark:from-slate-900 dark:to-orange-500/[0.05] shadow-sm"
          >
            <div className="flex items-center justify-between pb-3 border-b border-slate-200 dark:border-white/10 mb-4">
              <h4 className="text-lg font-bold text-slate-900 dark:text-white">
                {node.attributes?.title || 'Editorial Verdict'}
              </h4>
              <span className="text-xs font-mono font-bold px-2.5 py-1 rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400">
                Review Scorecard
              </span>
            </div>

            <div className="grid grid-cols-[repeat(auto-fit,minmax(110px,1fr))] gap-2.5">
              {scoreEntries.map(([metric, val]) => (
                <div
                  key={metric}
                  className="p-3 rounded-2xl bg-white dark:bg-slate-800/80 border border-slate-200/60 dark:border-white/5 flex flex-col justify-between"
                >
                  <span className="text-xs font-semibold text-slate-500 dark:text-slate-400 truncate">
                    {metric}
                  </span>
                  <div className="text-2xl font-mono font-extrabold text-orange-500 mt-1">
                    {typeof val === 'number' ? val.toFixed(1) : val}
                  </div>
                </div>
              ))}
            </div>
          </div>
        );
      }

      case 'section': {
        const children = node.children || [];
        return (
          <section key={node.id} className="my-6 p-6 rounded-3xl border border-slate-200 dark:border-white/10 bg-slate-50/40 dark:bg-white/[0.01]">
            {children.map((childId) => renderNode(childId))}
          </section>
        );
      }

      case 'columns': {
        const count = node.attributes?.columns_count || (node.children || []).length || 2;
        const ratio = node.attributes?.ratio || (count === 3 ? '33-33-33' : count === 4 ? '25-25-25-25' : '50-50');
        const gap = node.attributes?.gap || 'gap-6';
        const children = node.children || [];

        const getGridTemplate = (c: number, r: string) => {
          if (viewportMode === 'mobile' || (node.responsive?.mobileStack && viewportMode !== 'desktop')) {
            return 'minmax(0, 1fr)';
          }
          if (c === 2) {
            if (r === '60-40') return 'minmax(0, 3fr) minmax(0, 2fr)';
            if (r === '70-30') return 'minmax(0, 7fr) minmax(0, 3fr)';
            if (r === '30-70') return 'minmax(0, 3fr) minmax(0, 7fr)';
            return 'repeat(2, minmax(0, 1fr))';
          }
          if (c === 3) {
            if (r === '25-50-25') return 'minmax(0, 1fr) minmax(0, 2fr) minmax(0, 1fr)';
            return 'repeat(3, minmax(0, 1fr))';
          }
          if (c === 4) return 'repeat(4, minmax(0, 1fr))';
          return `repeat(${c}, minmax(0, 1fr))`;
        };

        const gapStyle =
          gap === 'gap-2' ? '0.5rem' : gap === 'gap-4' ? '1rem' : gap === 'gap-8' ? '2rem' : '1.5rem';

        return (
          <div
            key={node.id}
            style={{
              display: 'grid',
              gridTemplateColumns: getGridTemplate(count, ratio),
              gap: gapStyle,
            }}
            className="my-6 w-full min-w-0 max-w-full"
          >
            {children.map((childId) => (
              <div key={childId} className="min-w-0 max-w-full overflow-hidden">
                {renderNode(childId)}
              </div>
            ))}
          </div>
        );
      }

      case 'column': {
        const children = node.children || [];
        return (
          <div key={node.id} className="min-w-0 max-w-full space-y-3">
            {children.map((childId) => renderNode(childId))}
          </div>
        );
      }

      case 'table': {
        const headers: string[] = node.attributes?.headers || ['Attribute', 'Specification', 'Status'];
        const data: string[][] = node.attributes?.data || [];
        return (
          <div key={node.id} className="my-6 overflow-x-auto rounded-2xl border border-slate-200 dark:border-white/10 shadow-xs">
            <table className="w-full text-left text-sm border-collapse">
              <thead>
                <tr className="bg-slate-50 dark:bg-white/5 border-b border-slate-200 dark:border-white/10 text-xs font-semibold text-slate-700 dark:text-slate-300">
                  {headers.map((h, i) => (
                    <th key={i} className="px-4 py-3">{h}</th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                {data.map((row, rIdx) => (
                  <tr key={rIdx} className="hover:bg-slate-50/50 dark:hover:bg-white/[0.02]">
                    {row.map((cell, cIdx) => (
                      <td key={cIdx} className="px-4 py-2.5 text-slate-800 dark:text-slate-200">
                        {renderInlineMarkdown(cell, `${node.id}_${rIdx}_${cIdx}`)}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        );
      }

      case 'gallery': {
        const images: string[] = node.attributes?.images || [];
        const cols = node.attributes?.columns || 3;
        return (
          <div key={node.id} className="my-6">
            <div
              style={{
                display: 'grid',
                gridTemplateColumns: `repeat(${cols}, minmax(0, 1fr))`,
                gap: '0.75rem',
              }}
              className="w-full"
            >
              {images.map((imgUrl, i) => (
                <div key={i} className="aspect-video rounded-xl overflow-hidden border border-slate-200 dark:border-white/10 bg-slate-900 shadow-xs">
                  <img src={imgUrl} alt={`Gallery item ${i + 1}`} className="w-full h-full object-cover" loading="lazy" />
                </div>
              ))}
            </div>
            {node.attributes?.caption && (
              <p className="text-center text-xs text-slate-500 dark:text-slate-400 mt-2 italic">
                {node.attributes.caption}
              </p>
            )}
          </div>
        );
      }

      case 'video': {
        const url = node.attributes?.url;
        if (!url) return null;
        return (
          <div key={node.id} className="my-6">
            <div className="rounded-2xl overflow-hidden border border-slate-800 bg-black shadow-md">
              <video
                src={url}
                poster={node.attributes?.poster}
                controls
                playsInline
                className="w-full max-h-[500px]"
              />
            </div>
          </div>
        );
      }

      case 'audio': {
        const url = node.attributes?.url;
        if (!url) return null;
        return (
          <div key={node.id} className="my-4 p-4 rounded-2xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/5 flex flex-col gap-2">
            <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
              {node.attributes?.title || 'Audio Track'} {node.attributes?.artist && `— ${node.attributes.artist}`}
            </div>
            <audio src={url} controls className="w-full" />
          </div>
        );
      }

      case 'accordion': {
        const items: { title: string; content: string }[] = node.attributes?.items || [];
        return (
          <div key={node.id} className="my-6 space-y-2">
            {items.map((item, idx) => (
              <details key={idx} className="group rounded-2xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-4 open:bg-slate-50 dark:open:bg-white/[0.04] transition">
                <summary className="font-semibold text-sm cursor-pointer list-none flex items-center justify-between text-slate-900 dark:text-white">
                  <span>{item.title}</span>
                  <span className="text-slate-400 group-open:rotate-90 transition-transform text-xs font-mono">▶</span>
                </summary>
                <div className="mt-3 text-sm text-slate-700 dark:text-slate-300 leading-relaxed border-t border-slate-200/60 dark:border-white/10 pt-3">
                  {renderInlineMarkdown(item.content, `${node.id}_acc_${idx}`)}
                </div>
              </details>
            ))}
          </div>
        );
      }

      case 'timeline': {
        const events: { date: string; title: string; description: string }[] = node.attributes?.events || [];
        return (
          <div key={node.id} className="my-6 pl-4 border-l-2 border-orange-500/40 space-y-6">
            {events.map((ev, idx) => (
              <div key={idx} className="relative pl-4">
                <div className="absolute -left-[23px] top-1.5 w-3 h-3 rounded-full bg-orange-500 border-2 border-white dark:border-slate-900 shadow-xs" />
                <span className="text-[11px] font-mono font-bold text-orange-500 uppercase tracking-wide">
                  {ev.date}
                </span>
                <h5 className="font-bold text-sm text-slate-900 dark:text-white mt-0.5">{ev.title}</h5>
                <p className="text-xs text-slate-600 dark:text-slate-300 mt-1 leading-relaxed">{ev.description}</p>
              </div>
            ))}
          </div>
        );
      }

      case 'button': {
        const text = node.attributes?.text || 'Learn More';
        const url = sanitizeSafeUrl(node.attributes?.url);
        const style = node.attributes?.style || 'primary';
        return (
          <div key={node.id} className="my-6 flex items-center justify-center">
            <a
              href={url}
              target="_blank"
              rel="noopener noreferrer"
              className={`px-6 py-2.5 rounded-xl font-bold text-sm transition shadow-sm inline-flex items-center gap-2 ${
                style === 'secondary'
                  ? 'bg-slate-200 dark:bg-white/10 hover:bg-slate-300 dark:hover:bg-white/20 text-slate-800 dark:text-white'
                  : 'bg-orange-500 hover:bg-orange-600 text-white'
              }`}
            >
              <span>{text}</span>
              <IconExternalLink className="w-3.5 h-3.5" />
            </a>
          </div>
        );
      }

      default:
        return null;
    }
  };

  const isMobileView = viewportMode === 'mobile';
  const isTabletView = viewportMode === 'tablet';

  const containerClasses = isMobileView
    ? 'w-full max-w-[390px] mx-auto px-4 py-6 text-sm'
    : isTabletView
    ? 'w-full max-w-[768px] mx-auto px-6 py-8 text-base'
    : 'w-full max-w-4xl mx-auto px-8 py-10 text-base';

  const titleClasses = isMobileView
    ? 'text-2xl font-extrabold tracking-tight text-slate-900 dark:text-white leading-snug'
    : isTabletView
    ? 'text-3xl font-extrabold tracking-tight text-slate-900 dark:text-white leading-tight'
    : 'text-3xl sm:text-4xl md:text-5xl font-extrabold tracking-tight text-slate-900 dark:text-white leading-[1.15]';

  return (
    <article className={`${containerClasses} transition-all duration-300`}>
      {/* Header Banner */}
      <header className="mb-6 space-y-3">
        <div className="flex flex-wrap items-center gap-2 text-xs font-semibold text-slate-500">
          <span className="px-2.5 py-0.5 rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 font-bold uppercase tracking-wide">
            {categoryTag}
          </span>
          {sourceName && (
            <>
              <span>•</span>
              <span>{sourceName}</span>
            </>
          )}
          {readMinutes && (
            <>
              <span>•</span>
              <span>{readMinutes} min read</span>
            </>
          )}
        </div>

        {title && (
          <h1 className={titleClasses}>
            {title}
          </h1>
        )}

        {coverImageUrl && (
          <div className="rounded-3xl overflow-hidden border border-slate-200 dark:border-white/10 max-h-[500px] shadow-lg bg-slate-950">
            <img
              src={coverImageUrl}
              alt={title || 'Cover image'}
              className="w-full h-auto object-cover max-h-[500px]"
            />
          </div>
        )}
      </header>

      {/* Main Block Content */}
      <div className="space-y-1">
        {doc.root_ids.map((rootId) => renderNode(rootId))}
      </div>
    </article>
  );
};
