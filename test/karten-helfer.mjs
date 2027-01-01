#!/usr/bin/env node
/* Nachgebauter Kartenhelfer für die Tests: antwortet wie helfer/karte.swift, aber immer mit demselben winzigen grünen Bild und
   ohne Netz. Besondere Breiten: 666 stürzt ab, 667 schweigt, 668 meldet einen Fehler, 669 braucht eine Weile. Mit
   WATTBUCH_KARTE_MIT=<Datei> schreibt er jede Frage mit. */
import fs from 'node:fs';
import { createInterface } from 'node:readline';
const BILD = Buffer.from('/9j/4AAQSkZJRgABAQAASABIAAD/4QBARXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAAqACAAQAAAABAAAACKADAAQAAAABAAAACAAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgACAAIAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMABgYGBgYGCgYGCg4KCgoOEg4ODg4SFxISEhISFxwXFxcXFxccHBwcHBwcHCIiIiIiIicnJycnLCwsLCwsLCwsLP/bAEMBBwcHCwoLEwoKEy4fGh8uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLv/dAAQAAf/aAAwDAQACEQMRAD8A4uiiivOPAP/Z', 'base64');
createInterface({ input: process.stdin }).on('line', z => {
  const f = JSON.parse(z); if (process.env.WATTBUCH_KARTE_MIT) fs.appendFileSync(process.env.WATTBUCH_KARTE_MIT, z + '\n');
  if (f.b === 666) process.exit(3); if (f.b === 667) return;
  if (f.b === 668) { process.stdout.write(JSON.stringify({ n: f.n, fehler: 'kein Netz' }) + '\n'); return; }
  /* in zwei Stücken, wie es bei großen Bildern kommt */
  const los = () => { process.stdout.write(JSON.stringify({ n: f.n, laenge: BILD.length }) + '\n'); process.stdout.write(BILD.subarray(0, 50)); setTimeout(() => process.stdout.write(BILD.subarray(50)), 5); };
  setTimeout(los, f.b === 669 ? 250 : 5);
}).on('close', () => process.exit(0));
