// Combining two paths (iOS 16's CGPathCreateCopyBy...), for iOS 15.
//
// The union is exact with the winding rule: both outlines turned the same way. What is cut out of a path is exact when it lies inside
// it, which is what apps do for holes and cutouts: the second outline turned the other way. The part that two paths share is exact
// when one of them is convex (a rectangle, a circle, a rounded rectangle), as straight pieces. Anything else gives the first path.
#include <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct { CGPoint *points; size_t count, room; } Line;
typedef struct { Line *lines; size_t count, room; } Lines;

static void addPoint(Lines *all, CGPoint p) {
    if (!all->count) return;
    Line *line = &all->lines[all->count - 1];
    if (line->count == line->room) { line->room = line->room ? line->room * 2 : 32; line->points = reallocf(line->points, line->room * sizeof p); if (!line->points) { line->count = line->room = 0; return; } }
    line->points[line->count++] = p;
}
static void startLine(Lines *all) {
    if (all->count == all->room) { all->room = all->room ? all->room * 2 : 8; all->lines = reallocf(all->lines, all->room * sizeof *all->lines); if (!all->lines) { all->count = all->room = 0; return; } }
    all->lines[all->count++] = (Line){0};
}
static CGPoint last(Lines *all) { Line *l = all->count ? &all->lines[all->count - 1] : NULL; return l && l->count ? l->points[l->count - 1] : CGPointZero; }
static void flattenElement(void *info, const CGPathElement *e) {
    Lines *all = info; const CGPoint *p = e->points; enum { STEPS = 16 };
    switch (e->type) {
        case kCGPathElementMoveToPoint: startLine(all); addPoint(all, p[0]); break;
        case kCGPathElementAddLineToPoint: addPoint(all, p[0]); break;
        case kCGPathElementAddQuadCurveToPoint: {
            CGPoint a = last(all);
            for (int i = 1; i <= STEPS; i++) { CGFloat t = (CGFloat)i / STEPS, u = 1 - t; addPoint(all, CGPointMake(u * u * a.x + 2 * u * t * p[0].x + t * t * p[1].x, u * u * a.y + 2 * u * t * p[0].y + t * t * p[1].y)); }
            break;
        }
        case kCGPathElementAddCurveToPoint: {
            CGPoint a = last(all);
            for (int i = 1; i <= STEPS; i++) {
                CGFloat t = (CGFloat)i / STEPS, u = 1 - t, b0 = u * u * u, b1 = 3 * u * u * t, b2 = 3 * u * t * t, b3 = t * t * t;
                addPoint(all, CGPointMake(b0 * a.x + b1 * p[0].x + b2 * p[1].x + b3 * p[2].x, b0 * a.y + b1 * p[0].y + b2 * p[1].y + b3 * p[2].y));
            }
            break;
        }
        case kCGPathElementCloseSubpath: break;
    }
}
static Lines flatten(CGPathRef path) { Lines all = {0}; if (path) CGPathApply(path, &all, flattenElement); return all; }
static void drop(Lines *all) { for (size_t i = 0; i < all->count; i++) free(all->lines[i].points); free(all->lines); *all = (Lines){0}; }
static CGFloat area(const Line *l) {
    CGFloat sum = 0;
    for (size_t i = 0; i < l->count; i++) { CGPoint a = l->points[i], b = l->points[(i + 1) % l->count]; sum += a.x * b.y - b.x * a.y; }
    return sum / 2;
}
static CGFloat largestArea(const Lines *all) { CGFloat found = 0; for (size_t i = 0; i < all->count; i++) { CGFloat a = area(&all->lines[i]); if (fabs(a) > fabs(found)) found = a; } return found; }
static bool convex(const Line *l) {
    int sign = 0;
    if (l->count < 3) return false;
    for (size_t i = 0; i < l->count; i++) {
        CGPoint a = l->points[i], b = l->points[(i + 1) % l->count], c = l->points[(i + 2) % l->count];
        CGFloat turn = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x), size = hypot(b.x - a.x, b.y - a.y) * hypot(c.x - b.x, c.y - b.y);
        if (fabs(turn) <= size * 1e-3) continue;
        int s = turn > 0 ? 1 : -1;
        if (sign && s != sign) return false;
        sign = s;
    }
    return sign != 0;
}

// ---- turned the other way round, curves included ----------------------------------------------------------------------------------
typedef struct { CGPathElementType type; CGPoint p[3]; } Step;
typedef struct { Step *steps; size_t count, room; } Steps;
static void keepStep(void *info, const CGPathElement *e) {
    static const int points[] = {1, 1, 2, 3, 0};
    Steps *s = info;
    if (s->count == s->room) { s->room = s->room ? s->room * 2 : 64; s->steps = reallocf(s->steps, s->room * sizeof(Step)); if (!s->steps) { s->count = s->room = 0; return; } }
    Step *step = &s->steps[s->count++]; step->type = e->type;
    memcpy(step->p, e->points, points[e->type] * sizeof(CGPoint));
}
static CGPoint endOf(const Step *s) { return s->type == kCGPathElementAddQuadCurveToPoint ? s->p[1] : s->type == kCGPathElementAddCurveToPoint ? s->p[2] : s->p[0]; }
static void addReversed(CGMutablePathRef into, CGPathRef path) {
    Steps all = {0}; CGPathApply(path, &all, keepStep);
    for (size_t first = 0; first < all.count;) {
        size_t end = first + 1; while (end < all.count && all.steps[end].type != kCGPathElementMoveToPoint) end++;
        size_t stop = end; bool closed = false;
        while (stop > first + 1 && all.steps[stop - 1].type == kCGPathElementCloseSubpath) { stop--; closed = true; }
        CGPoint at = endOf(&all.steps[stop - 1]);
        CGPathMoveToPoint(into, NULL, at.x, at.y);
        for (size_t i = stop - 1; i > first; i--) {
            CGPoint to = endOf(&all.steps[i - 1]); const Step *s = &all.steps[i];
            if (s->type == kCGPathElementAddLineToPoint) CGPathAddLineToPoint(into, NULL, to.x, to.y);
            else if (s->type == kCGPathElementAddQuadCurveToPoint) CGPathAddQuadCurveToPoint(into, NULL, s->p[0].x, s->p[0].y, to.x, to.y);
            else if (s->type == kCGPathElementAddCurveToPoint) CGPathAddCurveToPoint(into, NULL, s->p[1].x, s->p[1].y, s->p[0].x, s->p[0].y, to.x, to.y);
        }
        if (closed) CGPathCloseSubpath(into);
        first = end;
    }
    free(all.steps);
}
static CGFloat turn(CGPathRef path) { Lines l = flatten(path); CGFloat a = largestArea(&l); drop(&l); return a; }
static CGPathRef together(CGPathRef a, CGPathRef b, bool same) {
    CGMutablePathRef made = CGPathCreateMutableCopy(a);
    if ((turn(a) * turn(b) >= 0) == same) CGPathAddPath(made, NULL, b); else addReversed(made, b);
    return made;
}

// ---- the part inside a convex outline ----------------------------------------------------------------------------------------------
static CGPathRef inside(Lines *subject, const Line *clip) {
    CGFloat way = area(clip) >= 0 ? 1 : -1;
    CGMutablePathRef made = CGPathCreateMutable();
    for (size_t n = 0; n < subject->count; n++) {
        Lines now = {0}; startLine(&now);
        for (size_t i = 0; i < subject->lines[n].count; i++) addPoint(&now, subject->lines[n].points[i]);
        for (size_t k = 0; k < clip->count && now.count && now.lines[0].count; k++) {
            CGPoint a = clip->points[k], b = clip->points[(k + 1) % clip->count];
            if (hypot(b.x - a.x, b.y - a.y) < 1e-9) continue;
            Lines next = {0}; startLine(&next);
            Line *line = &now.lines[0];
#define SIDE(p) (way * ((b.x - a.x) * ((p).y - a.y) - (b.y - a.y) * ((p).x - a.x)))
            for (size_t i = 0; i < line->count; i++) {
                CGPoint p = line->points[i], q = line->points[(i + 1) % line->count]; CGFloat sp = SIDE(p), sq = SIDE(q);
                if (sp >= 0) addPoint(&next, p);
                if ((sp >= 0) != (sq >= 0)) { CGFloat t = sp / (sp - sq); addPoint(&next, CGPointMake(p.x + t * (q.x - p.x), p.y + t * (q.y - p.y))); }
            }
            drop(&now); now = next;
        }
        if (now.count && now.lines[0].count > 2) { CGPathAddLines(made, NULL, now.lines[0].points, now.lines[0].count); CGPathCloseSubpath(made); }
        drop(&now);
    }
    return made;
}

#define PUBLIC __attribute__((visibility("default")))
PUBLIC CGPathRef encoreUnion(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathCreateCopyByUnioningPath");
CGPathRef encoreUnion(CGPathRef a, CGPathRef b, bool evenOdd) {
    if (!a) return NULL;
    return !b || CGPathIsEmpty(b) ? CGPathCreateCopy(a) : CGPathIsEmpty(a) ? CGPathCreateCopy(b) : together(a, b, true);
}
PUBLIC CGPathRef encoreSubtract(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathCreateCopyBySubtractingPath");
CGPathRef encoreSubtract(CGPathRef a, CGPathRef b, bool evenOdd) {
    if (!a) return NULL;
    if (!b || CGPathIsEmpty(b)) return CGPathCreateCopy(a);
    CGRect box = CGPathGetPathBoundingBox(a), cut = CGPathGetPathBoundingBox(b);
    if (!CGRectIntersectsRect(box, cut)) return CGPathCreateCopy(a);
    CGRect ra, rb;
    if (CGPathIsRect(b, &rb) && CGRectContainsRect(rb, box)) return CGPathCreateMutable();
    if (CGPathIsRect(a, &ra) && !CGRectContainsRect(ra, cut)) {        // only what is over the rectangle can be cut from it
        Lines l = flatten(b); CGPoint corner[4] = {ra.origin, {CGRectGetMaxX(ra), ra.origin.y}, {CGRectGetMaxX(ra), CGRectGetMaxY(ra)}, {ra.origin.x, CGRectGetMaxY(ra)}};
        Line edge = {corner, 4, 4}; CGPathRef part = inside(&l, &edge), made = together(a, part, false);
        CGPathRelease(part); drop(&l); return made;
    }
    return together(a, b, false);
}
PUBLIC CGPathRef encoreIntersect(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathCreateCopyByIntersectingPath");
CGPathRef encoreIntersect(CGPathRef a, CGPathRef b, bool evenOdd) {
    if (!a) return NULL;
    if (!b) return CGPathCreateMutable();
    CGRect ba = CGPathGetPathBoundingBox(a), bb = CGPathGetPathBoundingBox(b), r;
    if (!CGRectIntersectsRect(ba, bb)) return CGPathCreateMutable();
    if (CGPathIsRect(a, &r) && CGRectContainsRect(r, bb)) return CGPathCreateCopy(b);
    if (CGPathIsRect(b, &r) && CGRectContainsRect(r, ba)) return CGPathCreateCopy(a);
    Lines la = flatten(a), lb = flatten(b); CGPathRef made;
    if (lb.count == 1 && convex(&lb.lines[0])) made = inside(&la, &lb.lines[0]);
    else if (la.count == 1 && convex(&la.lines[0])) made = inside(&lb, &la.lines[0]);
    else made = CGPathCreateCopy(a);
    drop(&la); drop(&lb);
    return made;
}
PUBLIC CGPathRef encoreEither(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathCreateCopyBySymmetricDifferenceOfPath");
CGPathRef encoreEither(CGPathRef a, CGPathRef b, bool evenOdd) { return !a ? NULL : !b ? CGPathCreateCopy(a) : encoreSubtract(a, b, evenOdd); }
PUBLIC CGPathRef encoreLineSubtract(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathCreateCopyOfLineBySubtractingPath");
CGPathRef encoreLineSubtract(CGPathRef a, CGPathRef b, bool evenOdd) { return a ? CGPathCreateCopy(a) : NULL; }
PUBLIC CGPathRef encoreLineIntersect(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathCreateCopyOfLineByIntersectingPath");
CGPathRef encoreLineIntersect(CGPathRef a, CGPathRef b, bool evenOdd) { return a ? CGPathCreateCopy(a) : NULL; }
PUBLIC CGPathRef encoreNormal(CGPathRef a, bool evenOdd) __asm__("_CGPathCreateCopyByNormalizing");
CGPathRef encoreNormal(CGPathRef a, bool evenOdd) { return a ? CGPathCreateCopy(a) : NULL; }
PUBLIC CGPathRef encoreFlat(CGPathRef a, CGFloat threshold) __asm__("_CGPathCreateCopyByFlattening");
CGPathRef encoreFlat(CGPathRef a, CGFloat threshold) {
    if (!a) return NULL;
    Lines l = flatten(a); CGMutablePathRef made = CGPathCreateMutable();
    for (size_t i = 0; i < l.count; i++) if (l.lines[i].count > 1) CGPathAddLines(made, NULL, l.lines[i].points, l.lines[i].count);
    drop(&l); return made;
}
PUBLIC bool encoreMeets(CGPathRef a, CGPathRef b, bool evenOdd) __asm__("_CGPathIntersectsPath");
bool encoreMeets(CGPathRef a, CGPathRef b, bool evenOdd) {
    if (!a || !b || !CGRectIntersectsRect(CGPathGetPathBoundingBox(a), CGPathGetPathBoundingBox(b))) return false;
    CGPathRef both = encoreIntersect(a, b, evenOdd); bool found = !CGPathIsEmpty(both); CGPathRelease(both); return found;
}
PUBLIC CFArrayRef encoreParts(CGPathRef a, bool evenOdd) __asm__("_CGPathCreateSeparateComponents");
CFArrayRef encoreParts(CGPathRef a, bool evenOdd) { const void *one[] = {a}; return a ? CFArrayCreate(NULL, one, 1, &kCFTypeArrayCallBacks) : NULL; }

// A color space iOS 15 does not have, by the name of the nearest one it has.
PUBLIC extern const CFStringRef encoreHLG __asm__("_kCGColorSpaceITUR_709_HLG");
const CFStringRef encoreHLG = CFSTR("kCGColorSpaceITUR_2100_HLG");
PUBLIC extern const CFStringRef encorePQ __asm__("_kCGColorSpaceITUR_709_PQ");
const CFStringRef encorePQ = CFSTR("kCGColorSpaceITUR_2100_PQ");
