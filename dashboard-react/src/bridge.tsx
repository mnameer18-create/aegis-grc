import React from 'react';
import { createRoot, type Root } from 'react-dom/client';
import Dashboard from './Dashboard';
import './dashboard.css';
import type { DashboardProps } from './types';

// Only one React root owns a given legacy dashboard mount point.
let root: Root | null = null;
let element: HTMLElement | null = null;

export function mount(node: HTMLElement, props: DashboardProps): void {
  if (element !== node) {
    root?.unmount();
    root = createRoot(node);
    element = node;
  }
  root!.render(<React.StrictMode><Dashboard {...props} /></React.StrictMode>);
}

export function unmount(): void {
  root?.unmount();
  root = null;
  element = null;
}
