import React, { useState, useRef } from 'react';
import {
  IconAlertCircle,
  IconArrowDown,
  IconArrowUp,
  IconBox,
  IconColumns,
  IconCopy,
  IconEyeOff,
  IconGripVertical,
  IconHeading,
  IconImage,
  IconPlus,
  IconSmartphone,
  IconTable,
  IconTablet,
  IconTrash,
  IconTv,
  IconUpload,
  IconYoutube,
} from '../MinimalistIcons';
import { BlockDocument, BlockNode, BlockType, ViewportMode } from '../../types/blockEditor';
import { getBlockDefinition, createBlockInstance } from '../../lib/blockRegistry';
import {
  moveBlock,
  moveBlockSibling,
  deleteBlock,
  duplicateBlock,
  updateBlock,
  insertBlockAt,
  wrapBlockInColumns,
  setColumnsCount,
  insertColumnsWithSlots,
} from '../../lib/blockOperations';

interface VisualEditingCanvasProps {
  document: BlockDocument;
  selectedBlockId: string | null;
  viewportMode: ViewportMode;
  onSelectBlock: (id: string | null) => void;
  onChangeDocument: (newDoc: BlockDocument) => void;
  onOpenMediaLibrary: (onSelectUrl: (url: string) => void) => void;
  accentColor?: string;
}

export const VisualEditingCanvas: React.FC<VisualEditingCanvasProps> = ({
  document: doc,
  selectedBlockId,
  viewportMode,
  onSelectBlock,
  onChangeDocument,
  onOpenMediaLibrary,
  accentColor = 'orange',
}) => {
  const [draggedBlockId, setDraggedBlockId] = useState<string | null>(null);
  const [dropTarget, setDropTarget] = useState<{
    parentId: string | null;
    index: number;
    position: 'before' | 'after' | 'inside';
  } | null>(null);

  // Helper to handle drops from palette or canvas reordering
  const handleDrop = (
    e: React.DragEvent,
    targetParentId: string | null,
    targetIndex: number
  ) => {
    e.preventDefault();
    e.stopPropagation();
    setDropTarget(null);

    const paletteBlockType = e.dataTransfer.getData('application/x-block-type') as BlockType;
    const internalDraggedId = e.dataTransfer.getData('text/plain') || draggedBlockId;

    if (paletteBlockType) {
      // Adding new block from palette
      const newBlock = createBlockInstance(paletteBlockType);
      const updatedDoc = insertBlockAt(doc, newBlock, targetParentId, targetIndex);
      onChangeDocument(updatedDoc);
      onSelectBlock(newBlock.id);
    } else if (internalDraggedId && doc.blocks[internalDraggedId]) {
      // Reordering existing block
      const updatedDoc = moveBlock(doc, internalDraggedId, targetParentId, targetIndex);
      onChangeDocument(updatedDoc);
      onSelectBlock(internalDraggedId);
    }

    setDraggedBlockId(null);
  };

  const handleDragOver = (
    e: React.DragEvent,
    parentId: string | null,
    index: number,
    position: 'before' | 'after' | 'inside' = 'before'
  ) => {
    e.preventDefault();
    e.stopPropagation();
    e.dataTransfer.dropEffect = 'move';
    setDropTarget({ parentId, index, position });
  };

  const handleDragLeave = (e: React.DragEvent) => {
    e.preventDefault();
  };

  // Render a single block node
  const renderBlock = (blockId: string, parentId: string | null, index: number): React.ReactNode => {
    const node = doc.blocks[blockId];
    if (!node) return null;

    const isSelected = selectedBlockId === blockId;
    const def = getBlockDefinition(node.type);
    const isHiddenInViewport =
      (viewportMode === 'mobile' && node.responsive?.hideOnMobile) ||
      (viewportMode === 'desktop' && node.responsive?.hideOnDesktop);

    return (
      <div
        key={node.id}
        data-block-id={node.id}
        className={`group relative mb-1.5 rounded-lg transition-all duration-150 min-w-0 max-w-full ${
          isHiddenInViewport ? 'opacity-40 grayscale-[40%]' : ''
        } ${
          isSelected
            ? 'ring-1.5 ring-orange-500 bg-orange-500/[0.02]'
            : 'hover:ring-1 hover:ring-slate-200 dark:hover:ring-white/10'
        }`}
        onMouseDown={(e) => {
          e.stopPropagation();
          onSelectBlock(node.id);
        }}
        onFocusCapture={() => onSelectBlock(node.id)}
      >
        {/* Hidden on current viewport indicator */}
        {isHiddenInViewport && (
          <div className="absolute top-1 right-1 z-20 px-2 py-0.5 rounded-md bg-slate-800/90 text-white text-[10px] font-mono pointer-events-none flex items-center gap-1 shadow-sm">
            <IconEyeOff className="w-3 h-3 text-amber-400" />
            <span>Hidden on {viewportMode}</span>
          </div>
        )}
        {/* Drop indicator before */}
        {dropTarget &&
          dropTarget.parentId === parentId &&
          dropTarget.index === index &&
          dropTarget.position === 'before' && (
            <div className="absolute -top-1.5 left-0 right-0 h-1 bg-orange-500 rounded-full z-30 shadow-xs animate-pulse" />
          )}

        {/* Floating Context Toolbar when selected */}
        {isSelected && (
          <div className="absolute -top-7 right-2 z-30 flex items-center gap-0.5 px-2 py-0.5 rounded-lg bg-slate-900 text-white shadow-xl border border-slate-700/80 text-[11px]">
            <span className="font-semibold px-1 text-orange-400 capitalize">
              {def.label}
            </span>
            <div className="h-3 w-px bg-slate-700 mx-0.5" />

            {/* Move Up */}
            <button
              type="button"
              title="Move up"
              aria-label={`Move ${def.label} block up`}
              onClick={(e) => {
                e.stopPropagation();
                onChangeDocument(moveBlockSibling(doc, node.id, 'up'));
              }}
              className="p-1 hover:bg-slate-700 rounded transition text-slate-300 hover:text-white"
            >
              <IconArrowUp className="w-3 h-3" />
            </button>

            {/* Move Down */}
            <button
              type="button"
              title="Move down"
              aria-label={`Move ${def.label} block down`}
              onClick={(e) => {
                e.stopPropagation();
                onChangeDocument(moveBlockSibling(doc, node.id, 'down'));
              }}
              className="p-1 hover:bg-slate-700 rounded transition text-slate-300 hover:text-white"
            >
              <IconArrowDown className="w-3 h-3" />
            </button>

            {/* Put Side-by-Side (Turn into 2 Columns) */}
            {node.type !== 'columns' && node.type !== 'column' && (
              <button
                type="button"
                title="Put side-by-side in columns"
                onClick={(e) => {
                  e.stopPropagation();
                  const { newDoc, columnsId } = wrapBlockInColumns(doc, node.id, 2);
                  onChangeDocument(newDoc);
                  onSelectBlock(columnsId);
                }}
                className="px-1.5 py-0.5 hover:bg-slate-700 rounded transition text-orange-400 hover:text-orange-300 flex items-center gap-1 text-[10px] font-semibold"
              >
                <IconColumns className="w-3 h-3" />
                <span>Side-by-Side</span>
              </button>
            )}

            {/* Duplicate */}
            <button
              type="button"
              title="Duplicate block"
              aria-label={`Duplicate ${def.label} block`}
              onClick={(e) => {
                e.stopPropagation();
                const { newDoc, newBlockId } = duplicateBlock(doc, node.id);
                onChangeDocument(newDoc);
                onSelectBlock(newBlockId);
              }}
              className="p-1 hover:bg-slate-700 rounded transition text-slate-300 hover:text-white"
            >
              <IconCopy className="w-3 h-3" />
            </button>

            {/* Delete */}
            <button
              type="button"
              title="Delete block"
              aria-label={`Delete ${def.label} block`}
              onClick={(e) => {
                e.stopPropagation();
                const newDoc = deleteBlock(doc, node.id);
                onChangeDocument(newDoc);
                onSelectBlock(null);
              }}
              className="p-1 hover:bg-red-950/80 text-red-400 hover:text-red-300 rounded transition"
            >
              <IconTrash className="w-3 h-3" />
            </button>
          </div>
        )}

        {/* Drag handle in hover gutter - Takes 0px from content */}
        <div
          draggable
          onDragStart={(e) => {
            setDraggedBlockId(node.id);
            e.dataTransfer.setData('text/plain', node.id);
            e.dataTransfer.effectAllowed = 'move';
          }}
          onDragEnd={() => {
            setDraggedBlockId(null);
            setDropTarget(null);
          }}
          className="absolute -left-5 top-1.5 cursor-grab active:cursor-grabbing p-0.5 text-slate-300 hover:text-slate-600 dark:hover:text-slate-200 opacity-0 group-hover:opacity-100 transition select-none z-10"
          title="Drag to reposition"
        >
          <IconGripVertical className="w-3.5 h-3.5" />
        </div>

        {/* Block Content with sleek compact padding */}
        <div className="relative min-w-0 max-w-full p-1">
          {renderBlockContent(node)}
        </div>

        {/* Drop indicator after */}
        {dropTarget &&
          dropTarget.parentId === parentId &&
          dropTarget.index === index &&
          dropTarget.position === 'after' && (
            <div className="absolute -bottom-1.5 left-0 right-0 h-1 bg-orange-500 rounded-full z-30 shadow-xs animate-pulse" />
          )}
      </div>
    );
  };

  // Render individual block types
  const renderBlockContent = (node: BlockNode) => {
    switch (node.type) {
      case 'paragraph': {
        return (
          <textarea
            value={node.content || ''}
            aria-label="Paragraph text content"
            onChange={(e) => {
              onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
            }}
            placeholder="Type your paragraph or markdown... (**bold**, *italic*, `code`, ||spoiler||)"
            rows={Math.max(2, (node.content || '').split('\n').length)}
            className="w-full bg-transparent border-none p-1 text-slate-800 dark:text-slate-100 placeholder-slate-400 dark:placeholder-slate-500 focus:outline-none focus:ring-0 resize-none text-base leading-relaxed"
          />
        );
      }

      case 'heading': {
        const level = node.attributes.level || 2;
        const fontClass =
          level === 1
            ? 'text-3xl font-extrabold tracking-tight'
            : level === 2
            ? 'text-2xl font-bold tracking-tight'
            : level === 3
            ? 'text-xl font-bold'
            : level === 4
            ? 'text-lg font-semibold'
            : 'text-base font-semibold';

        return (
          <div className="space-y-1">
            <div className="flex items-center gap-2 mb-1">
              <span className="text-[10px] font-mono px-1.5 py-0.5 rounded bg-orange-500/10 text-orange-600 dark:text-orange-400 font-bold uppercase">
                H{level}
              </span>
              <div className="flex items-center gap-1">
                {[1, 2, 3, 4, 5, 6].map((l) => (
                  <button
                    key={l}
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      onChangeDocument(
                        updateBlock(doc, node.id, { attributes: { level: l } })
                      );
                    }}
                    className={`text-[10px] font-bold px-1.5 py-0.5 rounded transition ${
                      level === l
                        ? 'bg-orange-500 text-white'
                        : 'bg-slate-100 dark:bg-white/5 text-slate-500 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    H{l}
                  </button>
                ))}
              </div>
            </div>
            <input
              type="text"
              aria-label={`Heading level ${level} text`}
              value={node.content || ''}
              onChange={(e) => {
                onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
              }}
              placeholder={`Enter H${level} Section Headline...`}
              className={`w-full bg-transparent border-none p-1 text-slate-900 dark:text-white placeholder-slate-400 dark:placeholder-slate-500 focus:outline-none focus:ring-0 ${fontClass}`}
            />
          </div>
        );
      }

      case 'quote': {
        return (
          <div className="border-l-4 border-orange-500 pl-4 py-2 space-y-2 bg-orange-500/[0.03] rounded-r-xl">
            <textarea
              aria-label="Quote text"
              value={node.content || ''}
              onChange={(e) => {
                onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
              }}
              placeholder="Enter memorable quote or citation..."
              rows={2}
              className="w-full bg-transparent border-none p-1 italic text-lg text-slate-800 dark:text-slate-100 placeholder-slate-400 focus:outline-none focus:ring-0 resize-none"
            />
            <input
              type="text"
              aria-label="Quote attribution or speaker"
              value={node.attributes.citation || ''}
              onChange={(e) => {
                onChangeDocument(
                  updateBlock(doc, node.id, {
                    attributes: { citation: e.target.value },
                  })
                );
              }}
              placeholder="— Quote attribution / speaker (e.g. Makoto Shinkai)"
              className="w-full bg-transparent text-xs text-slate-500 dark:text-slate-400 border-none p-1 focus:outline-none focus:ring-0"
            />
          </div>
        );
      }

      case 'callout': {
        const tone = node.attributes.tone || 'info';
        const toneClasses: Record<string, string> = {
          info: 'bg-blue-500/10 border-blue-500 text-blue-900 dark:text-blue-200',
          warning: 'bg-amber-500/10 border-amber-500 text-amber-900 dark:text-amber-200',
          success: 'bg-emerald-500/10 border-emerald-500 text-emerald-900 dark:text-emerald-200',
          alert: 'bg-rose-500/10 border-rose-500 text-rose-900 dark:text-rose-200',
        };

        return (
          <div className={`p-4 rounded-xl border-l-4 ${toneClasses[tone] || toneClasses.info} space-y-2`}>
            <div className="flex items-center gap-2">
              <IconAlertCircle className="w-4 h-4 shrink-0" />
              <input
                type="text"
                aria-label="Callout title"
                value={node.attributes.title || ''}
                onChange={(e) => {
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { title: e.target.value },
                    })
                  );
                }}
                placeholder="Callout title..."
                className="w-full bg-transparent font-bold text-sm focus:outline-none focus:ring-0"
              />
            </div>
            <textarea
              aria-label="Callout body text"
              value={node.content || ''}
              onChange={(e) => {
                onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
              }}
              placeholder="Callout body text..."
              rows={2}
              className="w-full bg-transparent border-none p-0 text-sm focus:outline-none focus:ring-0 resize-none opacity-90"
            />
          </div>
        );
      }

      case 'code_block': {
        return (
          <div className="rounded-xl overflow-hidden border border-slate-700/80 bg-slate-950 font-mono text-xs">
            <div className="flex items-center justify-between px-3 py-1.5 bg-slate-900 border-b border-slate-800 text-slate-400">
              <span className="text-[11px] font-semibold text-slate-300">
                {node.attributes.language || 'typescript'}
              </span>
              <input
                type="text"
                aria-label="Code block language"
                value={node.attributes.language || 'typescript'}
                onChange={(e) => {
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { language: e.target.value },
                    })
                  );
                }}
                className="bg-slate-800 text-slate-300 rounded px-1.5 py-0.5 text-[10px] w-24 text-right border-none focus:outline-none"
              />
            </div>
            <textarea
              aria-label="Code snippet"
              value={node.content || ''}
              onChange={(e) => {
                onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
              }}
              placeholder="// Insert preformatted code snippet..."
              rows={Math.max(3, (node.content || '').split('\n').length)}
              className="w-full bg-transparent p-3 text-emerald-400 font-mono text-xs focus:outline-none resize-none leading-relaxed"
            />
          </div>
        );
      }

      case 'list': {
        const isOrdered = node.attributes.listStyle === 'ordered';
        const isChecklist = node.attributes.listStyle === 'checklist';

        return (
          <div className="space-y-1">
            <div className="flex items-center gap-2 mb-1">
              <span className="text-[10px] font-semibold text-slate-400 uppercase">
                {node.attributes.listStyle || 'bullet'} list
              </span>
              <div className="flex items-center gap-1">
                {(['unordered', 'ordered', 'checklist'] as const).map((style) => (
                  <button
                    key={style}
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      onChangeDocument(
                        updateBlock(doc, node.id, { attributes: { listStyle: style } })
                      );
                    }}
                    className={`text-[10px] capitalize px-2 py-0.5 rounded font-medium transition ${
                      node.attributes.listStyle === style
                        ? 'bg-orange-500 text-white'
                        : 'bg-slate-100 dark:bg-white/5 text-slate-500'
                    }`}
                  >
                    {style}
                  </button>
                ))}
              </div>
            </div>
            <textarea
              aria-label="List items one per line"
              value={node.content || ''}
              onChange={(e) => {
                onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
              }}
              placeholder="List items (one per line)..."
              rows={Math.max(3, (node.content || '').split('\n').length)}
              className="w-full bg-slate-50/50 dark:bg-white/[0.02] border border-slate-200/60 dark:border-white/10 rounded-xl p-2.5 text-sm text-slate-800 dark:text-slate-100 focus:outline-none focus:ring-1 focus:ring-orange-500 resize-none font-sans"
            />
          </div>
        );
      }

      case 'spoiler': {
        return (
          <div className="p-3 rounded-xl border border-amber-500/30 bg-amber-500/5 space-y-2">
            <div className="flex items-center gap-2 text-amber-600 dark:text-amber-400 font-semibold text-xs">
              <IconEyeOff className="w-3.5 h-3.5" />
              <span>Plot Spoiler Container</span>
            </div>
            <textarea
              aria-label="Spoiler content"
              value={node.content || ''}
              onChange={(e) => {
                onChangeDocument(updateBlock(doc, node.id, { content: e.target.value }));
              }}
              placeholder="Enter spoiler text that will be blurred/hidden until clicked..."
              rows={2}
              className="w-full bg-transparent border-none p-1 text-sm text-slate-800 dark:text-slate-200 focus:outline-none resize-none"
            />
          </div>
        );
      }

      case 'divider': {
        return (
          <div className="py-4 flex items-center justify-center">
            <div className="w-full border-t border-slate-200 dark:border-white/15" />
          </div>
        );
      }

      case 'spacer': {
        const heightPx = node.attributes.heightPx || 32;
        return (
          <div
            style={{ height: `${heightPx}px` }}
            className="w-full flex items-center justify-center border-dashed border border-slate-300 dark:border-white/10 rounded-lg text-slate-400 text-xs select-none"
          >
            <span>Spacer ({heightPx}px)</span>
          </div>
        );
      }

      case 'image': {
        const url = node.attributes.url;
        return (
          <div className="space-y-2">
            {url ? (
              <div className="relative group/img rounded-xl overflow-hidden border border-slate-200 dark:border-white/10 max-h-[460px] flex items-center justify-center bg-slate-950">
                <img
                  src={url}
                  alt={node.attributes.alt || node.attributes.caption || 'Article image'}
                  className="max-h-[460px] w-auto object-contain mx-auto"
                />
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    onOpenMediaLibrary((newUrl) => {
                      onChangeDocument(
                        updateBlock(doc, node.id, {
                          attributes: { url: newUrl },
                        })
                      );
                    });
                  }}
                  className="absolute bottom-3 right-3 px-3 py-1.5 rounded-lg bg-slate-900/90 text-white text-xs font-medium shadow-lg hover:bg-slate-800 flex items-center gap-1.5 opacity-90 group-hover/img:opacity-100 transition"
                >
                  <IconUpload className="w-3.5 h-3.5" />
                  Replace Asset
                </button>
              </div>
            ) : (
              <div className="p-8 border-2 border-dashed border-slate-300 dark:border-white/15 rounded-2xl flex flex-col items-center justify-center gap-3 bg-slate-50/50 dark:bg-white/[0.02]">
                <div className="w-12 h-12 rounded-xl bg-orange-500/10 text-orange-500 flex items-center justify-center">
                  <IconImage className="w-6 h-6" />
                </div>
                <div className="text-center">
                  <p className="text-sm font-semibold text-slate-800 dark:text-slate-200">
                    No image asset selected
                  </p>
                  <p className="text-xs text-slate-500 mt-0.5">
                    Select from cloud media library (S3/R2) or paste a direct image URL
                  </p>
                </div>
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      onOpenMediaLibrary((newUrl) => {
                        onChangeDocument(
                          updateBlock(doc, node.id, {
                            attributes: { url: newUrl },
                          })
                        );
                      });
                    }}
                    className="px-3.5 py-1.5 rounded-xl bg-orange-500 text-white text-xs font-semibold hover:bg-orange-600 transition flex items-center gap-1.5 shadow-sm"
                  >
                    <IconUpload className="w-3.5 h-3.5" />
                    Open Media Library
                  </button>
                </div>
              </div>
            )}

            <input
              type="text"
              aria-label="Image caption or credit"
              value={node.attributes.caption || ''}
              onChange={(e) => {
                onChangeDocument(
                  updateBlock(doc, node.id, {
                    attributes: { caption: e.target.value },
                  })
                );
              }}
              placeholder="Image caption / credit attribution..."
              className="w-full text-center text-xs text-slate-500 dark:text-slate-400 bg-transparent border-none p-1 focus:outline-none focus:ring-0 italic"
            />
          </div>
        );
      }

      case 'youtube': {
        const videoId = node.attributes.video_id;
        return (
          <div className="space-y-2">
            <div className="flex items-center gap-2">
              <IconYoutube className="w-4 h-4 text-red-500" />
              <input
                type="text"
                aria-label="YouTube video URL or ID"
                value={videoId ? `https://www.youtube.com/watch?v=${videoId}` : ''}
                onChange={(e) => {
                  const input = e.target.value.trim();
                  let extracted = input;
                  const m = input.match(
                    /(?:youtube\.com\/(?:watch\?.*v=|embed\/|shorts\/)|youtu\.be\/)([A-Za-z0-9_-]{11})/
                  );
                  if (m) extracted = m[1];
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { video_id: extracted, url: input },
                    })
                  );
                }}
                placeholder="Paste YouTube Video URL or Video ID (e.g., dQw4w9WgXcQ)..."
                className="w-full text-xs bg-slate-100 dark:bg-white/5 border border-slate-200 dark:border-white/10 rounded-lg px-2.5 py-1.5 text-slate-800 dark:text-slate-100 focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
            </div>

            {videoId ? (
              <div className="relative aspect-video rounded-xl overflow-hidden border border-slate-700 bg-black shadow-md">
                <iframe
                  title="YouTube video player"
                  src={`https://www.youtube.com/embed/${videoId}?rel=0`}
                  allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
                  allowFullScreen
                  className="w-full h-full border-none"
                />
              </div>
            ) : (
              <div className="aspect-video rounded-xl border border-dashed border-slate-300 dark:border-white/15 bg-slate-50 dark:bg-white/[0.02] flex items-center justify-center text-slate-400 text-xs">
                YouTube Player Preview (Paste URL above)
              </div>
            )}
          </div>
        );
      }

      case 'rating_card': {
        const scores = node.attributes.scores || { Story: 9.0, Animation: 9.5, Sound: 8.5 };
        const scoreEntries = Object.entries(scores) as [string, number][];

        return (
          <div className="p-4 rounded-2xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] space-y-3">
            <div className="flex items-center justify-between">
              <input
                type="text"
                aria-label="Verdict scorecard title"
                value={node.attributes.title || 'Editorial Verdict'}
                onChange={(e) => {
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { title: e.target.value },
                    })
                  );
                }}
                placeholder="Verdict Title (e.g. Masterpiece Production)..."
                className="font-bold text-base bg-transparent text-slate-900 dark:text-white border-none p-0 focus:outline-none"
              />
              <span className="text-[11px] font-mono px-2 py-0.5 rounded-full bg-orange-500/10 text-orange-600 dark:text-orange-400 font-bold">
                Numerical Scorecard
              </span>
            </div>

            <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
              {scoreEntries.map(([metric, val]) => (
                <div
                  key={metric}
                  className="p-2.5 rounded-xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-white/10 flex items-center justify-between"
                >
                  <span className="text-xs font-medium text-slate-600 dark:text-slate-300 truncate">
                    {metric}
                  </span>
                  <input
                    type="number"
                    step="0.1"
                    min="0"
                    max="10"
                    aria-label={`${metric} score`}
                    value={val}
                    onChange={(e) => {
                      const num = parseFloat(e.target.value) || 0;
                      onChangeDocument(
                        updateBlock(doc, node.id, {
                          attributes: {
                            scores: { ...scores, [metric]: num },
                          },
                        })
                      );
                    }}
                    className="w-12 text-right font-mono font-bold text-xs bg-transparent border-none text-orange-500 focus:outline-none"
                  />
                </div>
              ))}
            </div>
          </div>
        );
      }

      case 'section': {
        const children = node.children || [];
        return (
          <div className="p-4 rounded-2xl border-2 border-dashed border-slate-300 dark:border-white/15 bg-slate-50/40 dark:bg-white/[0.01] space-y-3">
            <div className="flex items-center justify-between text-xs text-slate-500 font-semibold pb-2 border-b border-slate-200 dark:border-white/10">
              <div className="flex items-center gap-1.5">
                <IconBox className="w-3.5 h-3.5 text-orange-500" />
                <span>Section Container ({children.length} nested blocks)</span>
              </div>
            </div>

            {/* Render children inside container */}
            <div className="space-y-2 min-h-[60px]">
              {children.map((childId, childIdx) => renderBlock(childId, node.id, childIdx))}

              {children.length === 0 && (
                <div
                  onDragOver={(e) => handleDragOver(e, node.id, 0, 'inside')}
                  onDrop={(e) => handleDrop(e, node.id, 0)}
                  className="py-6 border-2 border-dashed border-slate-300/80 dark:border-white/10 rounded-xl flex items-center justify-center text-xs text-slate-400"
                >
                  Drop blocks here to nest inside section
                </div>
              )}
            </div>
          </div>
        );
      }

      case 'columns': {
        const count = node.attributes.columns_count || (node.children || []).length || 2;
        const ratio = node.attributes.ratio || (count === 3 ? '33-33-33' : count === 4 ? '25-25-25-25' : '50-50');
        const gap = node.attributes.gap || 'gap-4';
        const children = node.children || [];

        const getGridTemplate = (c: number, r: string) => {
          if (viewportMode === 'mobile') return '1fr';
          if (c === 2) {
            if (r === '60-40') return '3fr 2fr';
            if (r === '70-30') return '7fr 3fr';
            if (r === '30-70') return '3fr 7fr';
            return '1fr 1fr';
          }
          if (c === 3) {
            if (r === '25-50-25') return '1fr 2fr 1fr';
            return 'repeat(3, minmax(0, 1fr))';
          }
          if (c === 4) return 'repeat(4, minmax(0, 1fr))';
          return `repeat(${c}, minmax(0, 1fr))`;
        };

        const gapStyle =
          gap === 'gap-2' ? '0.5rem' : gap === 'gap-6' ? '1.5rem' : gap === 'gap-8' ? '2rem' : '0.875rem';

        return (
          <div className="relative w-full my-2.5 p-1 rounded-xl transition min-w-0 max-w-full space-y-1.5 border border-slate-200/70 dark:border-white/10 bg-slate-50/20 dark:bg-white/[0.01]">
            {/* Minimal Columns Header */}
            <div className="flex flex-wrap items-center justify-between gap-1.5 text-xs text-slate-500 font-semibold px-1 py-0.5 border-b border-slate-100 dark:border-white/5 select-none">
              <div className="flex items-center gap-1.5">
                <IconColumns className="w-3.5 h-3.5 text-orange-500" />
                <span className="font-bold text-[11px] text-slate-700 dark:text-slate-300">
                  {count} Columns ({ratio})
                </span>
              </div>

              {/* Quick Column Switchers (2, 3, 4) */}
              <div className="flex items-center gap-1">
                {[2, 3, 4].map((c) => (
                  <button
                    key={c}
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      onChangeDocument(setColumnsCount(doc, node.id, c));
                    }}
                    className={`px-1.5 py-0.5 rounded text-[10px] font-bold transition ${
                      count === c
                        ? 'bg-orange-500 text-white shadow-xs'
                        : 'bg-slate-200/60 dark:bg-white/10 text-slate-600 dark:text-slate-400 hover:bg-slate-300 dark:hover:bg-white/20'
                    }`}
                  >
                    {c} Cols
                  </button>
                ))}

                <button
                  type="button"
                  title="Add another column slot"
                  onClick={(e) => {
                    e.stopPropagation();
                    if (count < 6) {
                      onChangeDocument(setColumnsCount(doc, node.id, count + 1));
                    }
                  }}
                  className="px-1.5 py-0.5 rounded text-[10px] font-bold bg-slate-200/60 dark:bg-white/10 text-slate-600 dark:text-slate-400 hover:bg-orange-500 hover:text-white transition flex items-center gap-0.5"
                >
                  <IconPlus className="w-2.5 h-2.5" /> Col
                </button>
              </div>
            </div>

            {/* Zero-Overlap CSS Grid */}
            <div
              style={{
                display: 'grid',
                gridTemplateColumns: getGridTemplate(count, ratio),
                gap: gapStyle,
              }}
              className="w-full min-w-0 max-w-full"
            >
              {children.map((childId, colIdx) => {
                const childNode = doc.blocks[childId];
                if (!childNode) return null;
                if (childNode.type === 'column') {
                  return renderBlock(childId, node.id, colIdx);
                }
                return (
                  <div
                    key={childId}
                    className="min-w-0 max-w-full overflow-hidden p-1 rounded-lg border border-slate-200/60 dark:border-white/10"
                  >
                    {renderBlock(childId, node.id, colIdx)}
                  </div>
                );
              })}

              {children.length === 0 && (
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    onChangeDocument(setColumnsCount(doc, node.id, 2));
                  }}
                  className="col-span-full w-full py-4 border border-dashed border-slate-300/80 dark:border-white/10 rounded-lg flex items-center justify-center text-xs text-slate-400 cursor-pointer hover:border-orange-500 hover:text-orange-500 transition"
                >
                  <IconPlus className="w-3.5 h-3.5 mr-1" /> Click to scaffold 2 column slots
                </button>
              )}
            </div>
          </div>
        );
      }

      case 'column': {
        const slotChildren = node.children || [];
        const colIdx = (doc.blocks[node.parent_id || '']?.children || []).indexOf(node.id);
        const colNumber = colIdx >= 0 ? colIdx + 1 : 1;

        return (
          <div className="flex flex-col h-full min-w-0 max-w-full rounded-lg p-1.5 transition border border-dashed border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-white/40 dark:bg-slate-900/40">
            {/* Sleek Column Slot Header */}
            <div className="flex items-center justify-between text-[10px] font-mono text-slate-400 pb-1 mb-1 border-b border-slate-100 dark:border-white/5 select-none">
              <span className="font-bold uppercase text-orange-500">
                Col {colNumber}
              </span>
              <span className="text-slate-400">
                {slotChildren.length} {slotChildren.length === 1 ? 'item' : 'items'}
              </span>
            </div>

            {/* Child Blocks inside this column slot */}
            <div className="flex-1 space-y-1 min-h-[50px] min-w-0 max-w-full">
              {slotChildren.map((childId, childIdx) => renderBlock(childId, node.id, childIdx))}

              {slotChildren.length === 0 && (
                <div
                  onDragOver={(e) => handleDragOver(e, node.id, 0, 'inside')}
                  onDrop={(e) => handleDrop(e, node.id, 0)}
                  className="py-4 border border-dashed border-slate-200 dark:border-white/10 rounded-md flex items-center justify-center text-[11px] text-slate-400 text-center"
                >
                  <span>Drop content here</span>
                </div>
              )}
            </div>

            {/* Subtle Ghost Add Buttons inside this column */}
            <div className="pt-1 flex items-center justify-center gap-1 opacity-50 hover:opacity-100 transition">
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  const newBlock = createBlockInstance('paragraph');
                  const updated = insertBlockAt(doc, newBlock, node.id);
                  onChangeDocument(updated);
                  onSelectBlock(newBlock.id);
                }}
                className="px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/5 hover:bg-orange-500 hover:text-white text-slate-600 dark:text-slate-300 text-[10px] font-semibold flex items-center gap-0.5 transition"
              >
                <IconPlus className="w-2.5 h-2.5" /> Text
              </button>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  const newBlock = createBlockInstance('image');
                  const updated = insertBlockAt(doc, newBlock, node.id);
                  onChangeDocument(updated);
                  onSelectBlock(newBlock.id);
                }}
                className="px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/5 hover:bg-orange-500 hover:text-white text-slate-600 dark:text-slate-300 text-[10px] font-semibold flex items-center gap-0.5 transition"
              >
                <IconImage className="w-2.5 h-2.5" /> Image
              </button>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  const newBlock = createBlockInstance('heading');
                  newBlock.attributes.level = 3;
                  const updated = insertBlockAt(doc, newBlock, node.id);
                  onChangeDocument(updated);
                  onSelectBlock(newBlock.id);
                }}
                className="px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/5 hover:bg-orange-500 hover:text-white text-slate-600 dark:text-slate-300 text-[10px] font-semibold flex items-center gap-0.5 transition"
              >
                <IconHeading className="w-2.5 h-2.5" /> H3
              </button>
            </div>
          </div>
        );
      }
      case 'table': {
        const headers: string[] = node.attributes.headers || ['Col 1', 'Col 2', 'Col 3'];
        const data: string[][] = node.attributes.data || [
          ['Row 1', 'Item 1', 'Active'],
          ['Row 2', 'Item 2', 'Pending'],
        ];

        return (
          <div className="space-y-2 overflow-x-auto">
            <div className="flex items-center justify-between text-xs text-slate-500 font-semibold mb-1">
              <span className="flex items-center gap-1.5 font-bold">
                <IconTable className="w-3.5 h-3.5 text-orange-500" />
                Data Table ({headers.length} cols, {data.length} rows)
              </span>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  const newRow = new Array(headers.length).fill('New cell');
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { data: [...data, newRow] },
                    })
                  );
                }}
                className="text-[10px] font-bold text-orange-500 hover:text-orange-600 px-2 py-0.5 rounded bg-orange-500/10"
              >
                + Add Row
              </button>
            </div>

            <div className="overflow-x-auto rounded-xl border border-slate-200 dark:border-white/10">
              <table className="w-full text-xs text-left border-collapse">
                <thead>
                  <tr className="bg-slate-100 dark:bg-white/5 border-b border-slate-200 dark:border-white/10 font-semibold">
                    {headers.map((h, i) => (
                      <th key={i} className="p-2 text-slate-700 dark:text-slate-300">
                        <input
                          type="text"
                          aria-label={`Table column ${i + 1} header`}
                          value={h}
                          onChange={(e) => {
                            const updatedH = [...headers];
                            updatedH[i] = e.target.value;
                            onChangeDocument(
                              updateBlock(doc, node.id, {
                                attributes: { headers: updatedH },
                              })
                            );
                          }}
                          className="w-full bg-transparent border-none p-0 font-bold focus:outline-none"
                        />
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                  {data.map((row, rIdx) => (
                    <tr key={rIdx}>
                      {row.map((cell, cIdx) => (
                        <td key={cIdx} className="p-2">
                          <input
                            type="text"
                            aria-label={`Table row ${rIdx + 1} column ${cIdx + 1}`}
                            value={cell}
                            onChange={(e) => {
                              const updatedData = data.map((r, ri) =>
                                ri === rIdx
                                  ? r.map((c, ci) => (ci === cIdx ? e.target.value : c))
                                  : r
                              );
                              onChangeDocument(
                                updateBlock(doc, node.id, {
                                  attributes: { data: updatedData },
                                })
                              );
                            }}
                            className="w-full bg-transparent border-none p-0 focus:outline-none text-slate-800 dark:text-slate-200"
                          />
                        </td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        );
      }

      case 'gallery': {
        const images: string[] = node.attributes.images || [];
        return (
          <div className="space-y-2">
            <div className="flex items-center justify-between text-xs text-slate-500 font-semibold mb-1">
              <span className="flex items-center gap-1.5 font-bold">
                <IconImage className="w-3.5 h-3.5 text-orange-500" />
                Image Gallery ({images.length} assets)
              </span>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  onOpenMediaLibrary((url) => {
                    onChangeDocument(
                      updateBlock(doc, node.id, {
                        attributes: { images: [...images, url] },
                      })
                    );
                  });
                }}
                className="text-[10px] font-bold text-orange-500 hover:text-orange-600 px-2 py-0.5 rounded bg-orange-500/10 flex items-center gap-1"
              >
                <IconPlus className="w-2.5 h-2.5" /> Add Image
              </button>
            </div>

            <div className="grid grid-cols-2 md:grid-cols-3 gap-2">
              {images.map((imgUrl, i) => (
                <div key={i} className="relative group/gallery aspect-video rounded-xl overflow-hidden border border-slate-200 dark:border-white/10 bg-slate-950">
                  <img src={imgUrl} alt={`Gallery item ${i + 1}`} className="w-full h-full object-cover" />
                  <button
                    type="button"
                    aria-label={`Remove gallery image ${i + 1}`}
                    onClick={(e) => {
                      e.stopPropagation();
                      const updated = images.filter((_, idx) => idx !== i);
                      onChangeDocument(
                        updateBlock(doc, node.id, {
                          attributes: { images: updated },
                        })
                      );
                    }}
                    className="absolute top-1 right-1 p-1 rounded-md bg-black/70 text-red-400 opacity-0 group-hover/gallery:opacity-100 transition"
                  >
                    <IconTrash className="w-3 h-3" />
                  </button>
                </div>
              ))}
              {images.length === 0 && (
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    onOpenMediaLibrary((url) => {
                      onChangeDocument(
                        updateBlock(doc, node.id, {
                          attributes: { images: [url] },
                        })
                      );
                    });
                  }}
                  className="col-span-full w-full py-6 border-2 border-dashed border-slate-300 dark:border-white/10 rounded-xl flex items-center justify-center text-xs text-slate-400 cursor-pointer hover:border-orange-500 hover:text-orange-500 transition"
                >
                  <IconPlus className="w-4 h-4 mr-1" /> Add images to gallery from library
                </button>
              )}
            </div>
          </div>
        );
      }

      case 'video': {
        const url = node.attributes.url;
        return (
          <div className="space-y-2">
            <div className="flex items-center gap-2">
              <IconTv className="w-4 h-4 text-orange-500" />
              <input
                type="text"
                aria-label="Direct video URL"
                value={url || ''}
                onChange={(e) => {
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { url: e.target.value },
                    })
                  );
                }}
                placeholder="Direct MP4 / WebM Video URL..."
                className="w-full text-xs bg-slate-100 dark:bg-white/5 border border-slate-200 dark:border-white/10 rounded-lg px-2.5 py-1.5 text-slate-800 dark:text-slate-100 focus:outline-none focus:ring-1 focus:ring-orange-500"
              />
            </div>
            {url ? (
              <div className="rounded-xl overflow-hidden border border-slate-800 bg-black">
                <video src={url} controls className="w-full max-h-[400px]" />
              </div>
            ) : (
              <div className="py-6 rounded-xl border border-dashed border-slate-300 dark:border-white/15 flex items-center justify-center text-xs text-slate-400">
                HTML5 Video Player (Enter URL above)
              </div>
            )}
          </div>
        );
      }

      case 'audio': {
        const url = node.attributes.url;
        return (
          <div className="p-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/5 space-y-2">
            <div className="flex items-center gap-2">
              <input
                type="text"
                aria-label="Audio track title"
                value={node.attributes.title || ''}
                onChange={(e) => {
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { title: e.target.value },
                    })
                  );
                }}
                placeholder="Track Title (e.g. OST - Theme of Rimuru)..."
                className="flex-1 bg-transparent text-xs font-bold text-slate-800 dark:text-slate-200 focus:outline-none"
              />
              <input
                type="text"
                aria-label="Audio track URL"
                value={url || ''}
                onChange={(e) => {
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: { url: e.target.value },
                    })
                  );
                }}
                placeholder="MP3 / Audio URL..."
                className="flex-1 text-xs bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded px-2 py-1"
              />
            </div>
            {url && <audio src={url} controls className="w-full h-8" />}
          </div>
        );
      }

      case 'accordion': {
        const items: { title: string; content: string }[] = node.attributes.items || [
          { title: 'Section Title', content: 'Details and explanation...' },
        ];
        return (
          <div className="space-y-2">
            <div className="flex items-center justify-between text-xs text-slate-500 font-semibold mb-1">
              <span>Accordion Collapsible Group</span>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  onChangeDocument(
                    updateBlock(doc, node.id, {
                      attributes: {
                        items: [...items, { title: 'New Item', content: 'Item content...' }],
                      },
                    })
                  );
                }}
                className="text-[10px] font-bold text-orange-500 hover:text-orange-600 px-2 py-0.5 rounded bg-orange-500/10"
              >
                + Add Item
              </button>
            </div>
            {items.map((it, idx) => (
              <div key={idx} className="p-3 rounded-xl border border-slate-200 dark:border-white/10 space-y-1.5 bg-white dark:bg-slate-900">
                <input
                  type="text"
                  aria-label={`Accordion section ${idx + 1} title`}
                  value={it.title}
                  onChange={(e) => {
                    const updated = [...items];
                    updated[idx] = { ...updated[idx], title: e.target.value };
                    onChangeDocument(updateBlock(doc, node.id, { attributes: { items: updated } }));
                  }}
                  className="w-full text-xs font-bold bg-transparent text-slate-900 dark:text-white focus:outline-none"
                  placeholder="Accordion Title..."
                />
                <textarea
                  aria-label={`Accordion section ${idx + 1} content`}
                  value={it.content}
                  onChange={(e) => {
                    const updated = [...items];
                    updated[idx] = { ...updated[idx], content: e.target.value };
                    onChangeDocument(updateBlock(doc, node.id, { attributes: { items: updated } }));
                  }}
                  className="w-full text-xs text-slate-700 dark:text-slate-300 bg-transparent border-none p-0 focus:outline-none resize-none"
                  rows={2}
                  placeholder="Accordion body content..."
                />
              </div>
            ))}
          </div>
        );
      }

      case 'timeline': {
        const events: { date: string; title: string; description: string }[] =
          node.attributes.events || [{ date: '2024', title: 'Phase 1', description: 'Launch' }];
        return (
          <div className="space-y-3 pl-3 border-l-2 border-orange-500/40">
            {events.map((ev, idx) => (
              <div key={idx} className="space-y-1">
                <div className="flex items-center gap-2">
                  <input
                    type="text"
                    aria-label={`Timeline event ${idx + 1} date`}
                    value={ev.date}
                    onChange={(e) => {
                      const updated = [...events];
                      updated[idx] = { ...updated[idx], date: e.target.value };
                      onChangeDocument(updateBlock(doc, node.id, { attributes: { events: updated } }));
                    }}
                    placeholder="Year/Date..."
                    className="w-20 font-mono text-[11px] font-bold text-orange-500 bg-transparent focus:outline-none"
                  />
                  <input
                    type="text"
                    aria-label={`Timeline event ${idx + 1} title`}
                    value={ev.title}
                    onChange={(e) => {
                      const updated = [...events];
                      updated[idx] = { ...updated[idx], title: e.target.value };
                      onChangeDocument(updateBlock(doc, node.id, { attributes: { events: updated } }));
                    }}
                    placeholder="Milestone title..."
                    className="flex-1 font-bold text-xs bg-transparent text-slate-800 dark:text-white focus:outline-none"
                  />
                </div>
                <textarea
                  aria-label={`Timeline event ${idx + 1} description`}
                  value={ev.description}
                  onChange={(e) => {
                    const updated = [...events];
                    updated[idx] = { ...updated[idx], description: e.target.value };
                    onChangeDocument(updateBlock(doc, node.id, { attributes: { events: updated } }));
                  }}
                  placeholder="Description of milestone..."
                  className="w-full text-xs text-slate-600 dark:text-slate-400 bg-transparent border-none p-0 focus:outline-none resize-none"
                  rows={1}
                />
              </div>
            ))}
          </div>
        );
      }

      case 'button': {
        const text = node.attributes.text || 'Action Button';
        const url = node.attributes.url || 'https://';
        return (
          <div className="p-3 rounded-xl border border-slate-200 dark:border-white/10 flex items-center justify-center gap-3 bg-slate-50/50 dark:bg-white/[0.02]">
            <input
              type="text"
              aria-label="Button label"
              value={text}
              onChange={(e) => {
                onChangeDocument(
                  updateBlock(doc, node.id, {
                    attributes: { text: e.target.value },
                  })
                );
              }}
              placeholder="Button Label..."
              className="px-4 py-2 rounded-xl bg-orange-500 text-white font-bold text-xs text-center focus:outline-none shadow-xs"
            />
            <input
              type="text"
              aria-label="Button target URL"
              value={url}
              onChange={(e) => {
                onChangeDocument(
                  updateBlock(doc, node.id, {
                    attributes: { url: e.target.value },
                  })
                );
              }}
              placeholder="Target URL..."
              className="flex-1 text-xs bg-white dark:bg-slate-900 border border-slate-200 dark:border-white/10 rounded-lg px-2.5 py-1.5"
            />
          </div>
        );
      }

      default: {
        return (
          <div className="p-3 rounded-lg border border-slate-200 dark:border-white/10 text-xs text-slate-500">
            Block: {node.type} ({node.id})
          </div>
        );
      }
    }
  };

  // Viewport width styling
  const viewportContainerClasses =
    viewportMode === 'mobile'
      ? 'max-w-[390px] shadow-2xl border-x border-slate-300 dark:border-white/10 rounded-3xl min-h-[700px] px-4 py-6 bg-white dark:bg-slate-950 my-4'
      : viewportMode === 'tablet'
      ? 'max-w-[768px] shadow-xl border-x border-slate-300 dark:border-white/10 rounded-2xl min-h-[800px] px-6 py-8 bg-white dark:bg-slate-950 my-4'
      : 'w-full max-w-5xl pt-2 pb-8 px-4 bg-transparent';

  return (
    <div
      className="flex-1 overflow-y-auto px-4 pt-6 pb-12 flex flex-col items-center min-h-full"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onSelectBlock(null);
      }}
    >
      {/* Viewport Frame Header */}
      {viewportMode !== 'desktop' && (
        <div className="mb-3 px-3 py-1 rounded-full bg-slate-200 dark:bg-white/10 text-slate-600 dark:text-slate-300 text-xs font-mono flex items-center gap-2 select-none">
          {viewportMode === 'mobile' ? (
            <IconSmartphone className="w-3.5 h-3.5" />
          ) : (
            <IconTablet className="w-3.5 h-3.5" />
          )}
          <span>
            {viewportMode === 'mobile' ? 'Mobile Frame (390px)' : 'Tablet Frame (768px)'}
          </span>
        </div>
      )}

      {/* Main Canvas Document Area */}
      <div className={`transition-all duration-300 w-full ${viewportContainerClasses}`}>
        {doc.root_ids.map((id, idx) => renderBlock(id, null, idx))}

        {/* Bottom Drop Zone / Add Block */}
        <button
          type="button"
          onDragOver={(e) => handleDragOver(e, null, doc.root_ids.length, 'after')}
          onDrop={(e) => handleDrop(e, null, doc.root_ids.length)}
          className={`w-full mt-4 py-8 border-2 border-dashed rounded-2xl flex flex-col items-center justify-center gap-2 transition-all cursor-pointer ${
            dropTarget && dropTarget.parentId === null && dropTarget.index === doc.root_ids.length
              ? 'border-orange-500 bg-orange-500/10'
              : 'border-slate-300 dark:border-white/10 hover:border-slate-400 dark:hover:border-white/20 text-slate-400 hover:text-slate-600 dark:hover:text-slate-200'
          }`}
          onClick={(e) => {
            e.stopPropagation();
            const newBlock = createBlockInstance('paragraph');
            const updated = insertBlockAt(doc, newBlock, null);
            onChangeDocument(updated);
            onSelectBlock(newBlock.id);
          }}
        >
          <div className="w-8 h-8 rounded-full bg-slate-100 dark:bg-white/5 flex items-center justify-center">
            <IconPlus className="w-4 h-4" />
          </div>
          <span className="text-xs font-medium">Click to append paragraph or drag block from library</span>
        </button>
      </div>
    </div>
  );
};
