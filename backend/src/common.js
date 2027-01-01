import { z } from 'zod';
export class Rejection extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
export function check(ok, message, status = 422) {
  if (!ok) throw new Rejection(status, message);
}
export const text = (max, min = 1) =>
  z
    .string()
    .trim()
    .min(min)
    .max(max)
    .regex(/^[^\x00-\x09\x0b-\x1f\x7f]*$/);
export const id = z.string().regex(/^[\w-]{1,36}$/);
export const nik = z
  .string()
  .trim()
  .regex(/^[\w-]{3,32}$/);
export const email = z.email().max(190).toLowerCase();
export const password = z.string().min(10).max(128);
export const period = z.string().regex(/^20\d\d-(0[1-9]|1[012])$/);
export const date = z.iso.date().regex(/^20/);
export const money = z.int().min(0).max(10000000000);
export const dayMs = 86400000;
export const iso = (t) => new Date(t).toISOString();
export const day = (t) => iso(t + 7 * 3600000).slice(0, 10);
export const plus = (d, n) => iso(Date.parse(d) + n * dayMs).slice(0, 10);
export const lastDay = (m) => iso(Date.UTC(+m.slice(0, 4), +m.slice(5), 0)).slice(0, 10);
export const monthOffset = (d, n) =>
  iso(Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1 + n, 1)).slice(0, 7);
export const shifted = (d, m) => Date.parse(d + 'T00:00:00+07:00') + m * 60000;
export const endOf = (d, s) => shifted(d, s.end + (s.end <= s.start ? 1440 : 0));
export const range = (a, b) => {
  check(b >= a && Date.parse(b) - Date.parse(a) < 31 * dayMs, 'Pilih rentang 1–31 hari.');
  return Array.from({ length: 1 + (Date.parse(b) - Date.parse(a)) / dayMs }, (_, i) => plus(a, i));
};
export const score = (p) => Math.round((p.target * 40 + p.quality * 35 + p.team * 25) / 100);
