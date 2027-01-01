#!/usr/bin/env python3
"""Writes src/known_tests.blood: random expressions with their values to 32 digits, worked out here, apart from
reckon: Python's `decimal` at 80 digits for + - × ÷, powers, roots, ln and exp (`bc` is not on the build machine),
and series written out below for the angle functions. Fixed seed, so the file comes out the same.

    python3 tools/known.py > src/known_tests.blood
"""
import random
from decimal import Decimal as D, getcontext, localcontext, ROUND_HALF_EVEN

getcontext().prec = 80
getcontext().rounding = ROUND_HALF_EVEN
PI = D("3.141592653589793238462643383279502884197169399375105820974944592307816406286209")


def sin(x):
    term = total = x
    k = 1
    while abs(term) > D(10) ** -90:
        term *= -x * x / ((k + 1) * (k + 2))
        k += 2
        total += term
    return total


def cos(x):
    return sin(PI / 2 - x)


def atan(x):
    if abs(x) > 1:
        return PI / 2 * (1 if x > 0 else -1) - atan(1 / x)
    for _ in range(4):
        x = x / (1 + (1 + x * x).sqrt())
    term = total = x
    k = 1
    while abs(term) > D(10) ** -90:
        term *= -x * x
        k += 2
        total += term / k
    return total * 16


def number(r):
    kind = r.randrange(6)
    if kind == 0:
        return str(r.randrange(1, 10))
    if kind == 1:
        return str(r.randrange(1, 100000))
    if kind == 2:
        return f"{r.randrange(0, 1000)}.{r.randrange(1, 10 ** r.randrange(1, 12))}"
    if kind == 3:
        return f"0.{r.randrange(1, 10 ** 8):08d}"
    if kind == 4:
        return str(r.randrange(10 ** 15, 10 ** 22))
    return str(r.randrange(1, 100))


OPS = {"+": lambda a, b: a + b, "-": lambda a, b: a - b, "*": lambda a, b: a * b, "/": lambda a, b: a / b}


def chain(r):
    n = r.randrange(2, 7)
    return [D(0)], [number(r) for _ in range(n)], [r.choice("+-*/") for _ in range(n - 1)]


def with_precedence(nums, ops):
    terms, signs = [D(nums[0])], []
    for op, x in zip(ops, nums[1:]):
        if op in "*/":
            terms[-1] = OPS[op](terms[-1], D(x))
        else:
            signs.append(op)
            terms.append(D(x))
    v = terms[0]
    for op, x in zip(signs, terms[1:]):
        v = OPS[op](v, x)
    return v


def text(nums, ops):
    return nums[0] + "".join(o + x for o, x in zip(ops, nums[1:]))


def cases(r):
    for _ in range(120):
        _, nums, ops = chain(r)
        yield "p d", text(nums, ops), with_precedence(nums, ops)
    for _ in range(50):
        _, nums, ops = chain(r)
        v = D(nums[0])
        for op, x in zip(ops, nums[1:]):
            v = OPS[op](v, D(x))
        yield "a d", text(nums, ops), v
    for _ in range(25):
        a, b, c, d = (number(r) for _ in range(4))
        yield "p d", f"({a}+{b})*({c}-{d})/{a}", (D(a) + D(b)) * (D(c) - D(d)) / D(a)
        yield "p d", f"{a}+{b}%", D(a) + D(a) * D(b) / 100
        yield "p d", f"{a}-{b}%", D(a) - D(a) * D(b) / 100
        yield "p d", f"{a}*{b}%", D(a) * (D(b) / 100)
    for _ in range(12):
        a = f"{r.randrange(1, 50)}.{r.randrange(1, 100)}"
        b = f"{r.randrange(-8, 8)}.{r.randrange(1, 100)}"
        n = r.randrange(2, 40)
        small = f"0.{r.randrange(1, 10 ** 6):06d}"
        x = D(a)
        yield "p d", f"{a}^{b}", x ** D(b)
        yield "p d", f"{a}^{n}", x ** n
        yield "p d", f"sqrt({a})", x.sqrt()
        yield "p d", f"cbrt({a})", (x.ln() / 3).exp()
        yield "p d", f"{a} root 7", (x.ln() / 7).exp()
        yield "p d", f"ln({a})", x.ln()
        yield "p d", f"ln(1.{small[2:]})", D("1." + small[2:]).ln()
        yield "p d", f"log({a})", x.log10()
        yield "p d", f"{a} logy {n}", x.ln() / D(n).ln()
        yield "p d", f"exp({b})", D(b).exp()
        yield "p d", f"exp({a}*{n})", (x * n).exp()
        yield "p d", f"{n}!", D(__import__("math").factorial(n))
        deg = f"{r.randrange(-3000, 3000)}.{r.randrange(1, 100)}"
        rad = D(deg) * PI / 180
        yield "p d", f"sin({deg})", sin(rad % (2 * PI))
        yield "p d", f"cos({deg})", cos(rad % (2 * PI))
        yield "p d", f"tan({deg})", sin(rad % (2 * PI)) / cos(rad % (2 * PI))
        yield "p r", f"sin({a})", sin(x % (2 * PI))
        yield "p r", f"cos({a})", cos(x % (2 * PI))
        yield "p r", f"atan({b})", atan(D(b))
        yield "p d", f"atan({a})", atan(x) * 180 / PI
        yield "p r", f"asin({small})", atan(D(small) / (1 - D(small) ** 2).sqrt())
        yield "p d", f"acos({small})", (PI / 2 - atan(D(small) / (1 - D(small) ** 2).sqrt())) * 180 / PI
        for y, name in ((D(b), b), (D(small), small)):
            e, f = y.exp(), (-y).exp()
            yield "p d", f"sinh({name})", (e - f) / 2
            yield "p d", f"cosh({name})", (e + f) / 2
            yield "p d", f"tanh({name})", (e - f) / (e + f)
            yield "p d", f"asinh({name})", (y + (y * y + 1).sqrt()).ln()
        yield "p d", f"acosh({a}+1)", (x + 1 + ((x + 1) ** 2 - 1).sqrt()).ln()
        yield "p d", f"atanh({small})", ((1 + D(small)) / (1 - D(small))).ln() / 2


def main():
    lines = []
    for how, expr, value in cases(random.Random(1)):
        with localcontext() as c:
            c.prec = 32
            shown = +value
        lines.append(f"{how}|{expr}|{shown}")
    print("""// Written by tools/known.py: do not edit.
namespace reckon

const KNOWN: str = r#\"""")
    print("\n".join(lines))
    print('''"#

test "known values: ''' + str(len(lines)) + ''' expressions to 32 digits" {
    let wrong = 0u64
    for line in KNOWN.lines() {
        if line.is_empty() { continue }
        let f = line.split("|")
        let order: Order = if f[0].starts_with("a") { .AtOnce } else { .Precedence }
        let angle: Angle = if f[0].ends_with("r") { .Radians } else { .Degrees }
        let got = value(f[1], order, angle)?.to_digits(32)
        let want = Num.parse(f[2].replace("E+", "e").replace("E", "e"))?.to_digits(32)
        if got.keep() != want.keep() {
            wrong += 1
            dbg("${f[0]} ${f[1]}: got ${got.keep()} want ${want.keep()}")
        }
    }
    assert wrong == 0
}''')


main()
