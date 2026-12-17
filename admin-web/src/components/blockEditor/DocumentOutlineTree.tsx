import React from 'react';
import {
  IconArrowDown,
  IconArrowUp,
  IconBox,
  IconColumns,
  IconCopy,
  IconHeading,
  IconImage,
  IconTrash,
  IconType,
  IconYoutube,
} from '../MinimalistIcons';
import { BlockDocument, BlockNode } from '../../types/blockEditor';
import { moveBlockSibling, duplicateBlock, deleteBlock } from '../../lib/blockOperations';

interface DocumentOutlineTreeProps {
  document: BlockDocument;
  selectedBlockId: string | null;
  onSelectBlock: (id: string) => void;
  onChangeDocument?: (newDoc: BlockDocument) => void;
  onMoveBlock?: (id: string, direction: -1 | 1) => void;
  onDuplicateBlock?: (id: string) => void;
  onDeleteBlock?: (id: string) => void;
}

export const DocumentOutlineTree: React.FC<DocumentOutlineTreeProps> = ({
  document,
  selectedBlockId,
  onSelectBlock,
  onChangeDocument,
  onMoveBlock,
  onDuplicateBlock,
  onDeleteBlock,
}) => {
  const handleMove = (id: string, dir: -1 | 1) => {
    if (onMoveBlock) {
      onMoveBlock(id, dir);
    } else if (onChangeDocument) {
      onChangeDocument(moveBlockSibling(document, id, dir === -1 ? 'up' : 'down'));
    }
  };

  const handleDuplicate = (id: string) => {
    if (onDuplicateBlock) {
      onDuplicateBlock(id);
    } else if (onChangeDocument) {
      const { newDoc, newBlockId } = duplicateBlock(document, id);
      onChangeDocument(newDoc);
      onSelectBlock(newBlockId);
    }
  };

  const handleDelete = (id: string) => {
    if (onDeleteBlock) {
      onDeleteBlock(id);
    } else if (onChangeDocument) {
      onChangeDocument(deleteBlock(document, id));
    }
  };
  const getBlockIcon = (type: string) => {
    switch (type) {
      case 'section':
        return <IconBox className="h-3.5 w-3.5 text-blue-500" />;
      case 'columns':
      case 'column':
        return <IconColumns className="h-3.5 w-3.5 text-indigo-500" />;
      case 'heading':
        return <IconHeading className="h-3.5 w-3.5 text-amber-500" />;
      case 'image':
      case 'gallery':
        return <IconImage className="h-3.5 w-3.5 text-emerald-500" />;
      case 'youtube':
      case 'video':
        return <IconYoutube className="h-3.5 w-3.5 text-rose-500" />;
      default:
        return <IconType className="h-3.5 w-3.5 text-slate-400" />;
    }
  };

  const renderNode = (nodeId: string, depth = 0) => {
    const node: BlockNode | undefined = document.blocks[nodeId];
    if (!node) return null;

    const isSelected = selectedBlockId === nodeId;
    const hasChildren = node.children && node.children.length > 0;
    const summary =
      node.content?.trim() ||
      node.attributes?.title ||
      node.attributes?.caption ||
      (node.type === 'columns' ? `${node.attributes?.columns_count || 2} Columns` : node.type);

    return (
      <div key={node.id} className="space-y-0.5">
        <div
          style={{ paddingLeft: `${Math.max(6, depth * 14)}px` }}
          className={`group flex items-center justify-between py-1.5 pr-2 rounded-lg text-xs transition select-none ${
            isSelected
              ? 'bg-orange-500/10 border border-orange-500/40 text-orange-600 dark:text-orange-400 font-semibold'
              : 'hover:bg-slate-100 dark:hover:bg-white/5 text-slate-700 dark:text-slate-300'
          }`}
        >
          <button
            type="button"
            onClick={() => onSelectBlock(node.id)}
            aria-label={`Select ${node.type} block: ${summary}`}
            aria-current={isSelected ? 'true' : undefined}
            className="flex items-center gap-1.5 min-w-0 flex-1 text-left cursor-pointer"
          >
            {getBlockIcon(node.type)}
            <span className="truncate max-w-[130px] font-mono text-[11px]">
              {summary}
            </span>
          </button>

          <div className="flex items-center gap-0.5 opacity-0 group-hover:opacity-100 transition">
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                handleMove(node.id, -1);
              }}
              className="p-0.5 rounded text-slate-400 hover:text-orange-500"
              title="Move Up"
              aria-label={`Move ${node.type} block up`}
            >
              <IconArrowUp className="h-3 w-3" />
            </button>
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                handleMove(node.id, 1);
              }}
              className="p-0.5 rounded text-slate-400 hover:text-orange-500"
              title="Move Down"
              aria-label={`Move ${node.type} block down`}
            >
              <IconArrowDown className="h-3 w-3" />
            </button>
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                handleDuplicate(node.id);
              }}
              className="p-0.5 rounded text-slate-400 hover:text-orange-500"
              title="Duplicate"
              aria-label={`Duplicate ${node.type} block`}
            >
              <IconCopy className="h-3 w-3" />
            </button>
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                handleDelete(node.id);
              }}
              className="p-0.5 rounded text-slate-400 hover:text-rose-500"
              title="Delete"
              aria-label={`Delete ${node.type} block`}
            >
              <IconTrash className="h-3 w-3" />
            </button>
          </div>
        </div>

        {hasChildren && (
          <div className="space-y-0.5 border-l border-slate-200/60 dark:border-white/5 ml-3">
            {node.children.map((childId) => renderNode(childId, depth + 1))}
          </div>
        )}
      </div>
    );
  };

  return (
    <div className="flex flex-col h-full space-y-2 text-xs min-h-0">
      <div className="flex items-center justify-between text-[11px] text-slate-400 font-bold uppercase tracking-wider px-1 shrink-0">
        <span>Document Structure ({Object.keys(document.blocks).length} blocks)</span>
      </div>
      <div className="flex-1 min-h-0 overflow-y-auto space-y-0.5 pr-1">
        {document.root_ids.map((rootId) => renderNode(rootId, 0))}
      </div>
    </div>
  );
};
