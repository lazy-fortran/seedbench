// G1: translates a subset of Go to A2, as F1 does with a subset of Fortran. Written in this subset.
//
// In the subset: int, int32 and byte as elements, bool, string, arrays, slices as arguments, structs, functions with at most one
// result, constants, if, for, switch. Without: heap, pointers, maps, interfaces, closures, goroutines, packages. A slice exists only
// as an argument, so it cannot outlive its array. Every index and every division is checked, as Go demands.
//
// The translated program: t6 = global variables, t7 = frame, values in t0, right side of an operator in t1. A slice or string is a
// pair: address in t0, length in t2. Arguments are pushed from left to right, 8 bytes each, a pair as address and length.
package main

const (
	maxSource  = 4000000
	maxNames   = 20000
	maxSymbols = 40000
	maxHashes  = 16384
	maxTexts   = 200000
	window     = 6
)

const ( // tokens. A character c is c + 256, two characters c and d are c + 256 + 256*d
	tokenEnd = iota
	tokenNumber
	tokenText
	tokenName
)

const ( // classes of symbols
	noClass = iota
	aGlobal
	aLocal
	aFunction
	aConstant
	aType
	aField
)

const ( // types, and kinds of types. A type behind tString has its kind in typeKind
	tNone = iota
	tInt
	tInt32
	tByte
	tBool
	tUntyped
	tString
	tArray
	tSlice
	tStruct
)

const ( // words in the order in which they are entered
	noWord = iota
	wPackage
	wConst
	wVar
	wType
	wFunc
	wStruct
	wIf
	wElse
	wFor
	wSwitch
	wCase
	wDefault
	wBreak
	wContinue
	wReturn
	wIota
	wLen
	wTrue
	wFalse
	wInt
	wInt32
	wByte
	wBool
	wString
	wLast
)

const ( // instructions of A2
	noInstruction = iota
	iSet
	iCopy
	iAdd
	iSubtract
	iMultiply
	iDivide
	iRemainder
	iAnd
	iOr
	iXor
	iLeft
	iRight
	iEqual
	iNotEqual
	iLess
	iLessEqual
	iGreater
	iGreaterEqual
	iAddNumber
	iLoad8
	iLoad32
	iLoad64
	iStore8
	iStore32
	iStore64
	iPush
	iPop
	iAddress
	iStack
)

var source [maxSource]byte
var length, at, line int
var namePlace, nameLength, nameNext, nameSymbol [maxNames]int32
var hashName [maxHashes]int32
var names int

var symbols int
var symName, symClass, symType, symPlace, symNext, symBefore [maxSymbols]int32

var types int
var typeKind, typeElement, typeCount, typeSize, typeField [maxSymbols]int32

var kind, value, textLength int // present token
var text [maxTexts]byte
var texts, textBytes int
var textFirst, textSize [maxSymbols]int32

var xPlace bool // expression: a place, or a value in t0
var xType, xBase, xDistance int

var globals, frame, labels, returnLabel, breakLabel, continueLabel, resultType int
var hasBreak bool
var waiting int
var wOp, wA, wB, wN [window]int
var checks int
var checkLine, checkLabel [maxSymbols]int32

func say(s string) {
	for i := 0; i < len(s); i++ {
		put_error_byte(int(s[i]))
	}
}

func sayNumber(n int) {
	if n > 9 {
		sayNumber(n / 10)
	}
	put_error_byte('0' + n%10)
}

func fail(s string) {
	say("line ")
	sayNumber(line)
	say(": ")
	say(s)
	say(", near: ")
	for i := at; i < length && source[i] != 10; i++ {
		put_error_byte(int(source[i]))
	}
	put_error_byte(10)
	stop(1)
}

func limit(n int, most int) {
	if n >= most {
		fail("program too large")
	}
}

// ------ Output

func out(s string) {
	for i := 0; i < len(s); i++ {
		put_byte(int(s[i]))
	}
}

func outDigit(d int) {
	if d > 9 {
		put_byte('a' + d - 10)
	} else {
		put_byte('0' + d)
	}
}

func outHex(n int) {
	shift := 60
	for shift > 0 && (n>>shift)&15 == 0 {
		shift -= 4
	}
	for shift >= 0 {
		outDigit((n >> shift) & 15)
		shift -= 4
	}
}

func outRegister(r int) {
	out(" t")
	put_byte('0' + r)
}

func outLabel(n int) {
	out(" l")
	outHex(n)
}

func outName(name int) {
	out("f_")
	for i := 0; i < int(nameLength[name]); i++ {
		put_byte(int(source[int(namePlace[name])+i]))
	}
}

func outOp(op int) {
	switch op {
	case iSet:
		out("set")
	case iCopy:
		out("copy")
	case iAdd:
		out("add")
	case iSubtract:
		out("subtract")
	case iMultiply:
		out("multiply")
	case iDivide:
		out("divide")
	case iRemainder:
		out("remainder")
	case iAnd:
		out("and")
	case iOr:
		out("or")
	case iXor:
		out("xor")
	case iLeft:
		out("shift_left")
	case iRight:
		out("shift_right")
	case iAddNumber:
		out("add_number")
	case iLoad8:
		out("load8")
	case iLoad32:
		out("load32")
	case iLoad64:
		out("load64")
	case iStore8:
		out("store8")
	case iStore32:
		out("store32")
	case iStore64:
		out("store64")
	case iPush:
		out("push")
	case iPop:
		out("pop")
	case iAddress:
		out("address")
	case iStack:
		out("stack_to")
	}
}

func outComparison(op int) {
	switch op {
	case iEqual, iNotEqual:
		out("equal t0 t1")
	case iLess, iGreaterEqual:
		out("less t0 t1")
	default:
		out("less t1 t0\ncopy t0 t1")
	}
	if op == iNotEqual || op == iLessEqual || op == iGreaterEqual {
		out("\nset t1 1\nxor t0 t1")
	}
}

func outInstruction(i int) {
	op := wOp[i]
	if op >= iEqual && op <= iGreaterEqual {
		outComparison(op)
	} else {
		outOp(op)
		outRegister(wA[i])
		if op >= iCopy && op <= iRight || op >= iLoad8 && op <= iStore64 {
			outRegister(wB[i])
		}
		if op == iAddress {
			out(" d")
			outHex(wN[i])
		}
		if op == iSet {
			put_byte(' ')
			outHex(wN[i])
		}
		if op == iAddNumber || op >= iLoad8 && op <= iStore64 {
			put_byte(' ')
			outHex(wN[i] & 4294967295)
		}
	}
	put_byte(10)
}

func flush() {
	for i := 0; i < waiting; i++ {
		outInstruction(i)
	}
	waiting = 0
}

func instruction(op int, a int, b int, n int) {
	last := waiting - 1
	if waiting > 0 && a == 0 && b == 1 && (op == iAdd || op == iSubtract) {
		if wOp[last] == iSet && wA[last] == 1 { // a constant on the right
			wOp[last] = iAddNumber
			wA[last] = 0
			if op == iSubtract {
				wN[last] = 0 - wN[last]
			}
			return
		}
	}
	if waiting == window {
		outInstruction(0)
		waiting = window - 1
		for i := 0; i < waiting; i++ {
			wOp[i] = wOp[i+1]
			wA[i] = wA[i+1]
			wB[i] = wB[i+1]
			wN[i] = wN[i+1]
		}
	}
	wOp[waiting] = op
	wA[waiting] = a
	wB[waiting] = b
	wN[waiting] = n
	waiting++
}

// A value was pushed, another one computed in t0: first to t0, second to t1. No push if the second one is simple
func takeLeft() {
	last := waiting - 1
	if waiting > 1 && wOp[last-1] == iPush && wA[last-1] == 0 && wA[last] == 0 {
		if wOp[last] == iSet || wOp[last] >= iLoad8 && wOp[last] <= iLoad64 && wB[last] >= 6 {
			wOp[last-1] = wOp[last]
			wA[last-1] = 1
			wB[last-1] = wB[last]
			wN[last-1] = wN[last]
			waiting = last
			return
		}
	}
	instruction(iCopy, 1, 0, 0)
	instruction(iPop, 0, 0, 0)
}

func newLabel() int {
	labels++
	return labels
}

func putLabel(label int) {
	flush()
	out(":l")
	outHex(label)
	put_byte(10)
}

func jump(label int) {
	flush()
	out("jump")
	outLabel(label)
	put_byte(10)
}

func jumpIfZero(label int) {
	op := 0
	if waiting > 0 {
		op = wOp[waiting-1]
	}
	if op >= iEqual && op <= iGreaterEqual {
		waiting--
	}
	flush()
	switch op {
	case iEqual:
		out("jump_not_equal t0 t1")
	case iNotEqual:
		out("jump_equal t0 t1")
	case iLess:
		out("jump_less_equal t1 t0")
	case iLessEqual:
		out("jump_less t1 t0")
	case iGreater:
		out("jump_less_equal t0 t1")
	case iGreaterEqual:
		out("jump_less t0 t1")
	default:
		out("jump_is t0 0")
	}
	outLabel(label)
	put_byte(10)
}

// ------ Tokens

func isLetter(c int) bool {
	return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '_'
}

func isDigit(c int) bool {
	return c >= '0' && c <= '9'
}

func same(a int, b int, count int) bool {
	for i := 0; i < count; i++ {
		if source[a+i] != source[b+i] {
			return false
		}
	}
	return true
}

func findName(place int, count int) int { // the same number for the same name
	hash := 0
	for i := 0; i < count; i++ {
		hash = (hash*31 + int(source[place+i])) & (maxHashes - 1)
	}
	name := int(hashName[hash])
	for name != 0 {
		if int(nameLength[name]) == count && same(int(namePlace[name]), place, count) {
			return name
		}
		name = int(nameNext[name])
	}
	names++
	limit(names, maxNames)
	namePlace[names] = int32(place)
	nameLength[names] = int32(count)
	nameNext[names] = hashName[hash]
	hashName[hash] = int32(names)
	return names
}

func character() int { // in quotes, at is on it
	c := int(source[at])
	at++
	if c != '\\' {
		return c
	}
	c = int(source[at])
	at++
	switch c {
	case 'n':
		return 10
	case 't':
		return 9
	}
	return c
}

func endsStatement() bool { // a line that ends with this token ends a statement
	if kind == tokenName {
		return value > wLast || value >= wBreak && value <= wReturn || value >= wIota
	}
	return kind == tokenNumber || kind == tokenText || kind == ')'+256 || kind == ']'+256 || kind == '}'+256 ||
		kind == '+'+256+256*'+' || kind == '-'+256+256*'-'
}

func skip() bool { // blanks and comments. True if a statement ended with the line
	ends := endsStatement()
	for at < length {
		c := int(source[at])
		if c == '/' && source[at+1] == '/' {
			for source[at] != 10 {
				at++
			}
		} else if c == 10 {
			line++
			at++
			if ends {
				return true
			}
		} else if c == ' ' || c == 9 || c == 13 {
			at++
		} else {
			return false
		}
	}
	return false
}

func isPair(c int, d int) bool { // two characters that are one token
	if d == '=' {
		return c == '=' || c == '!' || c == '<' || c == '>' || c == ':' || c == '+' || c == '-'
	}
	return c == d && (c == '&' || c == '|' || c == '<' || c == '>' || c == '+' || c == '-')
}

func next() {
	if skip() {
		kind = ';' + 256
		return
	}
	kind = tokenEnd
	value = 0
	if at >= length {
		return
	}
	c := int(source[at])
	first := at
	if isLetter(c) {
		for isLetter(int(source[at])) || isDigit(int(source[at])) {
			at++
		}
		kind = tokenName
		value = findName(first, at-first)
	} else if isDigit(c) {
		kind = tokenNumber
		for isDigit(int(source[at])) {
			value = value*10 + int(source[at]) - '0'
			at++
		}
	} else if c == '\'' {
		at++
		kind = tokenNumber
		value = character()
		at++
	} else if c == '"' {
		at++
		kind = tokenText
		value = textBytes
		for source[at] != '"' {
			limit(textBytes+1, maxTexts)
			text[textBytes] = byte(character())
			textBytes++
		}
		at++
		textLength = textBytes - value
	} else {
		at++
		kind = c + 256
		if isPair(c, int(source[at])) {
			kind = kind + 256*int(source[at])
			at++
		}
	}
}

func is(c int) bool {
	return kind == c+256
}

func isTwo(c int, d int) bool {
	return kind == c+256+256*d
}

func isWord(word int) bool {
	return kind == tokenName && value == word
}

func take(c int) bool { // true if this character stood here
	if kind != c+256 {
		return false
	}
	next()
	return true
}

func expect(c int) {
	if !take(c) {
		say("missing: ")
		put_error_byte(c)
		put_error_byte(10)
		fail("syntax")
	}
}

func takeName() int {
	name := value
	if kind != tokenName || name <= wLast {
		fail("name expected")
	}
	next()
	return name
}

// ------ Symbols and types

func newSymbol(name int, class int, t int) int {
	symbols++
	limit(symbols, maxSymbols)
	symName[symbols] = int32(name)
	symClass[symbols] = int32(class)
	symType[symbols] = int32(t)
	symPlace[symbols] = 0
	symNext[symbols] = 0
	symBefore[symbols] = 0
	if class != aField {
		symBefore[symbols] = nameSymbol[name]
		nameSymbol[name] = int32(symbols)
	}
	return symbols
}

func leaveScope(count int) { // the symbols behind this number are no longer known
	for s := symbols; s > count; s-- {
		if symClass[s] == aLocal {
			nameSymbol[symName[s]] = symBefore[s]
		}
	}
}

func newType(k int, element int, count int, size int) int { // the same number for the same type
	if k != tStruct {
		for t := tString; t <= types; t++ {
			if int(typeKind[t]) == k && int(typeElement[t]) == element && int(typeCount[t]) == count {
				return t
			}
		}
	}
	types++
	limit(types, maxSymbols)
	typeKind[types] = int32(k)
	typeElement[types] = int32(element)
	typeCount[types] = int32(count)
	typeSize[types] = int32(size)
	return types
}

func aligned(n int, t int) int {
	size := int(typeSize[t])
	if size > 4 {
		size = 8
	}
	return (n + size - 1) / size * size
}

func constant() int { // sums and products from left to right, enough for the length of an array
	minus := take('-')
	n := value
	if kind == tokenName {
		s := int(nameSymbol[value])
		if symClass[s] != aConstant {
			fail("constant expected")
		}
		n = int(symPlace[s])
	} else if kind != tokenNumber {
		fail("constant expected")
	}
	next()
	if minus {
		n = 0 - n
	}
	if take('*') {
		return n * constant()
	}
	if take('+') {
		return n + constant()
	}
	return n
}

func readType() int {
	if take('[') {
		if take(']') {
			return newType(tSlice, readType(), 0, 16)
		}
		count := constant()
		expect(']')
		element := readType()
		if element == tString || typeKind[element] == tSlice {
			fail("strings and slices exist only as arguments")
		}
		return newType(tArray, element, count, count*int(typeSize[element]))
	}
	if kind != tokenName {
		fail("type expected")
	}
	word := value
	if word >= wInt && word <= wString {
		next()
		switch word {
		case wInt:
			return tInt
		case wInt32:
			return tInt32
		case wByte:
			return tByte
		case wBool:
			return tBool
		}
		return tString
	}
	if word == wStruct {
		next()
		return structType()
	}
	s := int(nameSymbol[word])
	if symClass[s] != aType {
		fail("type expected")
	}
	next()
	return int(symType[s])
}

func structType() int {
	t := newType(tStruct, 0, 0, 0)
	size := 0
	last := 0
	expect('{')
	for !take('}') {
		first := newSymbol(takeName(), aField, 0)
		for take(',') {
			newSymbol(takeName(), aField, 0)
		}
		end := symbols
		fieldType := readType()
		if fieldType == tString || typeKind[fieldType] == tSlice {
			fail("strings and slices exist only as arguments")
		}
		for f := first; f <= end; f++ {
			size = aligned(size, fieldType)
			symType[f] = int32(fieldType)
			symPlace[f] = int32(size)
			size += int(typeSize[fieldType])
			if last == 0 {
				typeField[t] = int32(f)
			} else {
				symNext[last] = int32(f)
			}
			last = f
		}
		if !is('}') {
			expect(';')
		}
	}
	typeSize[t] = int32((size + 7) / 8 * 8)
	return t
}

// ------ Expressions

func valueOf(t int) {
	xPlace = false
	xType = t
}

func load(r int, t int, base int, distance int) {
	switch t {
	case tByte, tBool:
		instruction(iLoad8, r, base, distance)
	case tInt32:
		instruction(iLoad32, r, base, distance)
	default:
		instruction(iLoad64, r, base, distance)
	}
}

func isScalar(t int) bool {
	return t < tString
}

func isPairType(t int) bool {
	return t == tString || typeKind[t] == tSlice
}

func toValue() {
	if !xPlace {
		return
	}
	if isPairType(xType) {
		instruction(iLoad64, 2, xBase, xDistance)
		instruction(iLoad64, 0, xBase, xDistance+8)
	} else if isScalar(xType) {
		load(0, xType, xBase, xDistance)
	} else {
		fail("an array or struct has no value here")
	}
	xPlace = false
}

func newCheck() int {
	if checks > 0 && int(checkLine[checks-1]) == line {
		return int(checkLabel[checks-1])
	}
	limit(checks, maxSymbols)
	checkLine[checks] = int32(line)
	checkLabel[checks] = int32(newLabel())
	checks++
	return int(checkLabel[checks-1])
}

func jumpOutside(a int, b int) { // unless 0 <= a < b
	label := newCheck()
	flush()
	out("jump_outside")
	outRegister(a)
	outRegister(b)
	outLabel(label)
	put_byte(10)
}

func scale(size int) {
	shift := 0
	for 1<<shift < size {
		shift++
	}
	if 1<<shift != size {
		instruction(iSet, 1, 0, size)
		instruction(iMultiply, 0, 1, 0)
	} else if shift > 0 {
		instruction(iSet, 1, 0, shift)
		instruction(iLeft, 0, 1, 0)
	}
}

func needsInt() { // the value of the expression is a number
	toValue()
	if xType != tInt && xType != tUntyped {
		fail("int expected")
	}
}

func element() { // [index] behind an array, a slice or a string
	base := xBase
	distance := xDistance
	t := xType
	pair := isPairType(t)
	count := int(typeCount[t])
	if !xPlace || typeKind[t] != tArray && !pair {
		fail("no array")
	}
	if base == 0 {
		instruction(iPush, 0, 0, 0)
	}
	expression()
	toValue()
	if xType != tInt && xType != tUntyped && xType != tInt32 && xType != tByte {
		fail("int expected")
	}
	expect(']')
	of := int(typeElement[t])
	if t == tString {
		of = tByte
	}
	last := waiting - 1
	if !pair && base > 0 && waiting > 0 && wOp[last] == iSet && wA[last] == 0 { // a constant
		if wN[last] < 0 || wN[last] >= count {
			fail("index outside the array")
		}
		xDistance = distance + wN[last]*int(typeSize[of])
		waiting = last
	} else {
		if base == 0 {
			instruction(iPop, 3, 0, 0)
			base = 3
		}
		if pair {
			instruction(iLoad64, 1, base, distance)
		} else {
			instruction(iSet, 1, 0, count)
		}
		jumpOutside(0, 1)
		scale(int(typeSize[of]))
		if pair {
			instruction(iLoad64, 1, base, distance+8)
			instruction(iAdd, 0, 1, 0)
			distance = 0
		} else {
			instruction(iAdd, 0, base, 0)
		}
		base = 0
		xDistance = distance
	}
	xPlace = true
	xType = of
	xBase = base
}

func hasColon() bool { // a[i:j] and not a[i]
	depth := 0
	if is(':') {
		return true
	}
	for i := at; i < length; i++ {
		c := int(source[i])
		if c == '[' || c == '(' {
			depth++
		}
		if c == ']' || c == ')' {
			if depth == 0 {
				return false
			}
			depth--
		}
		if c == ':' && depth == 0 {
			return true
		}
	}
	return false
}

func section() { // [low:high] behind an array, a slice or a string: a pair
	t := xType
	of := int(typeElement[t])
	if isPairType(t) {
		toValue()
	} else {
		if !xPlace || typeKind[t] != tArray {
			fail("no array")
		}
		if xBase != 0 {
			instruction(iCopy, 0, xBase, 0)
		}
		if xDistance != 0 {
			instruction(iAddNumber, 0, 0, xDistance)
		}
		instruction(iSet, 2, 0, int(typeCount[t]))
		t = newType(tSlice, of, 0, 16)
	}
	instruction(iPush, 0, 0, 0)
	instruction(iPush, 2, 0, 0)
	if is(':') {
		instruction(iSet, 0, 0, 0)
	} else {
		expression()
		needsInt()
	}
	expect(':')
	if is(']') {
		instruction(iCopy, 3, 0, 0)
		instruction(iPop, 0, 0, 0)
		instruction(iCopy, 4, 0, 0)
	} else {
		instruction(iPush, 0, 0, 0)
		expression()
		needsInt()
		instruction(iPop, 3, 0, 0)
		instruction(iPop, 4, 0, 0)
	}
	expect(']')
	instruction(iAddNumber, 4, 0, 1)
	jumpOutside(0, 4)
	instruction(iCopy, 2, 0, 0)
	instruction(iAddNumber, 0, 0, 1)
	jumpOutside(3, 0)
	instruction(iSubtract, 2, 3, 0)
	instruction(iCopy, 0, 3, 0)
	if t != tString {
		scale(int(typeSize[of]))
	}
	instruction(iPop, 1, 0, 0)
	instruction(iAdd, 0, 1, 0)
	valueOf(t)
}

func field() {
	if !xPlace || typeKind[xType] != tStruct {
		fail("no struct")
	}
	f := int(typeField[xType])
	for f != 0 && int(symName[f]) != value {
		f = int(symNext[f])
	}
	if f == 0 {
		fail("unknown field")
	}
	next()
	xType = int(symType[f])
	xDistance += int(symPlace[f])
}

func call(s int) {
	name := int(symName[s])
	argument := int(symNext[s])
	bytes := 0
	for !take(')') {
		if argument == 0 {
			fail("too many arguments")
		}
		expression()
		toValue()
		assignable(int(symType[argument]))
		instruction(iPush, 0, 0, 0)
		bytes += 8
		if isPairType(xType) {
			instruction(iPush, 2, 0, 0)
			bytes += 8
		}
		argument = int(symNext[argument])
		if !is(')') {
			expect(',')
		}
	}
	if argument != 0 {
		fail("argument missing")
	}
	flush()
	out("call ")
	outName(name)
	put_byte(10)
	if bytes > 0 {
		out("drop ")
		outHex(bytes)
		put_byte(10)
	}
	valueOf(int(symType[s]))
}

func assignable(t int) { // the value of the expression to a variable of this type
	if xType == tUntyped && t >= tInt && t <= tByte {
		return
	}
	if xType != t {
		fail("wrong type")
	}
}

func conversion(t int) {
	expect('(')
	expression()
	toValue()
	if xType == tBool || !isScalar(xType) {
		fail("number expected")
	}
	if t == tByte && xType != tByte {
		instruction(iSet, 1, 0, 255)
		instruction(iAnd, 0, 1, 0)
	}
	if t == tInt32 && xType != tInt32 && xType != tByte { // the low half with its sign
		flush()
		out("push t0\nstack_to t1\nload32 t0 t1 0\ndrop 8\n")
	}
	expect(')')
	valueOf(t)
}

func named(name int) {
	s := int(nameSymbol[name])
	if s == 0 {
		fail("unknown name")
	}
	switch symClass[s] {
	case aConstant:
		instruction(iSet, 0, 0, int(symPlace[s]))
		valueOf(tUntyped)
	case aFunction:
		expect('(')
		call(s)
	case aType:
		fail("a type has no value")
	default:
		xPlace = true
		xType = int(symType[s])
		xDistance = int(symPlace[s])
		xBase = 7
		if symClass[s] == aGlobal {
			xBase = 6
		}
	}
}

func primary() {
	if kind == tokenNumber {
		instruction(iSet, 0, 0, value)
		next()
		valueOf(tUntyped)
	} else if kind == tokenText {
		textFirst[texts] = int32(value)
		textSize[texts] = int32(textLength)
		instruction(iAddress, 0, 0, texts)
		instruction(iSet, 2, 0, textLength)
		texts++
		limit(texts, maxSymbols)
		next()
		valueOf(tString)
	} else if take('(') {
		expression()
		expect(')')
	} else if kind != tokenName {
		fail("expression expected")
	} else {
		word := value
		next()
		switch word {
		case wTrue, wFalse:
			instruction(iSet, 0, 0, wFalse-word)
			valueOf(tBool)
		case wInt:
			conversion(tInt)
		case wInt32:
			conversion(tInt32)
		case wByte:
			conversion(tByte)
		case wLen:
			lengthOf()
		default:
			named(word)
		}
	}
	for is('[') || is('.') {
		if take('.') {
			field()
		} else {
			next()
			if hasColon() {
				section()
			} else {
				element()
			}
		}
	}
}

func lengthOf() {
	expect('(')
	expression()
	if typeKind[xType] == tArray {
		instruction(iSet, 0, 0, int(typeCount[xType]))
	} else {
		if !isPairType(xType) {
			fail("no length")
		}
		if xPlace {
			instruction(iLoad64, 0, xBase, xDistance)
		} else {
			instruction(iCopy, 0, 2, 0)
		}
	}
	expect(')')
	valueOf(tInt)
}

func unary() {
	if take('-') {
		if kind == tokenNumber {
			value = 0 - value
			primary()
			return
		}
		unary()
		needsInt()
		instruction(iCopy, 1, 0, 0)
		instruction(iSet, 0, 0, 0)
		instruction(iSubtract, 0, 1, 0)
		valueOf(tInt)
	} else if take('!') {
		unary()
		needsBool()
		instruction(iSet, 1, 0, 0)
		instruction(iEqual, 0, 1, 0)
	} else {
		primary()
	}
}

func needsBool() {
	toValue()
	if xType != tBool {
		fail("bool expected")
	}
}

func level() int { // of the operator that stands here, 0 if there is none
	if is('*') || is('/') || is('%') || is('&') || isTwo('<', '<') || isTwo('>', '>') {
		return 5
	}
	if is('+') || is('-') || is('|') || is('^') {
		return 4
	}
	if isTwo('=', '=') || isTwo('!', '=') || is('<') || isTwo('<', '=') || is('>') || isTwo('>', '=') {
		return 3
	}
	if isTwo('&', '&') {
		return 2
	}
	if isTwo('|', '|') {
		return 1
	}
	return 0
}

func operator() int {
	op := iGreaterEqual
	switch kind - 256 {
	case '*':
		op = iMultiply
	case '/':
		op = iDivide
	case '%':
		op = iRemainder
	case '&':
		op = iAnd
	case '+':
		op = iAdd
	case '-':
		op = iSubtract
	case '|':
		op = iOr
	case '^':
		op = iXor
	case '<':
		op = iLess
	case '>':
		op = iGreater
	case '<' + 256*'<':
		op = iLeft
	case '>' + 256*'>':
		op = iRight
	case '<' + 256*'=':
		op = iLessEqual
	case '=' + 256*'=':
		op = iEqual
	case '!' + 256*'=':
		op = iNotEqual
	}
	next()
	return op
}

func shortcut(least int) { // && and ||: the second one only if the first one does not decide
	behind := newLabel()
	needsBool()
	next()
	if least == 2 {
		second := newLabel()
		jumpIfZero(second)
		binary(3)
		needsBool()
		jump(behind)
		putLabel(second)
		instruction(iSet, 0, 0, 0)
	} else {
		second := newLabel()
		jumpIfZero(second)
		instruction(iSet, 0, 0, 1)
		jump(behind)
		putLabel(second)
		binary(2)
		needsBool()
	}
	putLabel(behind)
}

func operate(op int, left int) { // left was pushed, the right value stands in t0
	right := xType
	if op == iLeft || op == iRight {
		right = tInt
	}
	t := left
	if t == tUntyped {
		t = right
	} else if right != tUntyped && right != t {
		fail("different types")
	}
	comparison := op >= iEqual && op <= iGreaterEqual
	if t == tBool && op != iEqual && op != iNotEqual || !isScalar(t) {
		fail("no operator for this type")
	}
	if !comparison && t != tInt && t != tUntyped {
		fail("in this subset only int has arithmetic")
	}
	takeLeft()
	if op == iDivide || op == iRemainder {
		last := waiting - 1
		if wOp[last] != iSet || wN[last] == 0 {
			label := newCheck()
			flush()
			out("jump_is t1 0")
			outLabel(label)
			put_byte(10)
		}
	}
	instruction(op, 0, 1, 0)
	if comparison {
		t = tBool
	}
	valueOf(t)
}

func binary(least int) {
	unary()
	l := level()
	for l >= least && l > 0 {
		if l < 3 {
			shortcut(l)
		} else {
			toValue()
			left := xType
			op := operator()
			instruction(iPush, 0, 0, 0)
			binary(l + 1)
			toValue()
			operate(op, left)
		}
		l = level()
	}
}

func expression() {
	binary(1)
}

// ------ Statements

func newVariable(name int, t int) int { // with the value 0
	s := newSymbol(name, aLocal, t)
	size := int(typeSize[t])
	frame = (frame + size + 7) / 8 * 8
	symPlace[s] = int32(0 - frame)
	if frame > 1000000 {
		fail("too many bytes of local variables")
	}
	return s
}

func clear(s int) {
	size := int(typeSize[symType[s]])
	if size <= 8 {
		instruction(iSet, 0, 0, 0)
		instruction(iStore64, 0, 7, int(symPlace[s]))
		return
	}
	top := newLabel()
	behind := newLabel()
	instruction(iCopy, 0, 7, 0)
	instruction(iAddNumber, 0, 0, int(symPlace[s]))
	instruction(iSet, 1, 0, (size+7)/8)
	instruction(iSet, 2, 0, 0)
	putLabel(top)
	out("jump_is t1 0")
	outLabel(behind)
	put_byte(10)
	instruction(iStore64, 2, 0, 0)
	instruction(iAddNumber, 0, 0, 8)
	instruction(iAddNumber, 1, 0, 4294967295)
	jump(top)
	putLabel(behind)
}

func localVariables() { // var a, b int
	first := symbols + 1
	newSymbol(takeName(), aLocal, tInt)
	for take(',') {
		newSymbol(takeName(), aLocal, tInt)
	}
	end := symbols
	t := readType()
	if isPairType(t) {
		fail("strings and slices exist only as arguments")
	}
	for s := first; s <= end; s++ {
		frame = (frame + int(typeSize[t]) + 7) / 8 * 8
		symPlace[s] = int32(0 - frame)
		symType[s] = int32(t)
		clear(s)
	}
	if frame > 1000000 {
		fail("too many bytes of local variables")
	}
}

func store(t int, base int, distance int) {
	switch t {
	case tByte, tBool:
		instruction(iStore8, 0, base, distance)
	case tInt32:
		instruction(iStore32, 0, base, distance)
	default:
		instruction(iStore64, 0, base, distance)
	}
}

func assign(op int) { // to the place in x. op = 0: =, otherwise += and so on
	t := xType
	base := xBase
	distance := xDistance
	if !xPlace || !isScalar(t) {
		fail("no variable with a single value")
	}
	if base == 0 {
		instruction(iPush, 0, 0, 0)
	}
	if op != 0 {
		toValue()
		instruction(iPush, 0, 0, 0)
	}
	if isTwo('+', '+') || isTwo('-', '-') {
		next()
		instruction(iSet, 0, 0, 1)
		valueOf(tUntyped)
	} else {
		next()
		expression()
		toValue()
	}
	if op != 0 {
		operate(op, t)
	}
	assignable(t)
	if base == 0 {
		instruction(iPop, 1, 0, 0)
		base = 1
	}
	store(t, base, distance)
}

func newValue(name int) { // name := expression
	next()
	expression()
	toValue()
	t := xType
	if t == tUntyped {
		t = tInt
	}
	if !isScalar(t) || t == tNone {
		fail("in this subset a new variable has a single value")
	}
	s := newVariable(name, t)
	store(t, 7, int(symPlace[s]))
}

func simpleStatement() {
	if kind == tokenName && value > wLast {
		i := at
		for source[i] == ' ' {
			i++
		}
		if source[i] == ':' && source[i+1] == '=' {
			name := takeName()
			newValue(name)
			return
		}
	}
	expression()
	if is('=') {
		assign(0)
	} else if isTwo('+', '=') || isTwo('+', '+') {
		assign(iAdd)
	} else if isTwo('-', '=') || isTwo('-', '-') {
		assign(iSubtract)
	}
}

func block() bool { // true if its end is never reached
	count := symbols
	ended := false
	expect('{')
	for !is('}') {
		if kind == tokenEnd {
			fail("} expected")
		}
		if is(';') {
			next()
		} else {
			ended = statement()
		}
	}
	next()
	leaveScope(count)
	return ended
}

func condition(label int) {
	needsBool()
	jumpIfZero(label)
}

func ifStatement() bool {
	behind := newLabel()
	expression()
	condition(behind)
	ended := block()
	if !isWord(wElse) {
		putLabel(behind)
		return false
	}
	next()
	other := behind
	behind = newLabel()
	jump(behind)
	putLabel(other)
	otherEnded := false
	if isWord(wIf) {
		next()
		otherEnded = ifStatement()
	} else {
		otherEnded = block()
	}
	putLabel(behind)
	return ended && otherEnded
}

func forStatement() bool {
	count := symbols
	oldBreak := breakLabel
	oldContinue := continueLabel
	oldHas := hasBreak
	hasBreak = false
	top := newLabel()
	step := top
	behind := newLabel()
	endless := is('{')
	if endless {
		putLabel(top)
	} else {
		if !hasSemicolon() {
			putLabel(top)
			expression()
			condition(behind)
		} else {
			simpleStatement()
			expect(';')
			step = newLabel()
			body := newLabel()
			putLabel(top)
			expression()
			condition(behind)
			jump(body)
			expect(';')
			putLabel(step)
			simpleStatement()
			jump(top)
			putLabel(body)
		}
	}
	breakLabel = behind
	continueLabel = step
	block()
	jump(step)
	putLabel(behind)
	ended := endless && !hasBreak
	breakLabel = oldBreak
	continueLabel = oldContinue
	hasBreak = oldHas
	leaveScope(count)
	return ended
}

func hasSemicolon() bool { // in this line, outside of quotes: the long form of for
	i := at
	for source[i] != 10 {
		if source[i] == '\'' {
			i += 2
		} else if source[i] == ';' {
			return true
		}
		i++
	}
	return false
}

func switchStatement() bool { // the value stands in the frame
	oldBreak := breakLabel
	oldHas := hasBreak
	hasBreak = false
	behind := newLabel()
	breakLabel = behind
	expression()
	toValue()
	t := xType
	if t == tUntyped {
		t = tInt
	}
	if !isScalar(t) || t == tBool {
		fail("number expected")
	}
	frame += 8
	slot := 0 - frame
	instruction(iStore64, 0, 7, slot)
	expect('{')
	ended := true
	hasDefault := false
	for !take('}') {
		nextCase := newLabel()
		if isWord(wDefault) {
			next()
			hasDefault = true
		} else {
			if !isWord(wCase) || hasDefault {
				fail("case expected, default is the last one")
			}
			caseValues(slot, t, nextCase)
		}
		expect(':')
		count := symbols
		bodyEnded := false
		for !isWord(wCase) && !isWord(wDefault) && !is('}') {
			if is(';') {
				next()
			} else {
				bodyEnded = statement()
			}
		}
		leaveScope(count)
		ended = ended && bodyEnded
		jump(behind)
		putLabel(nextCase)
	}
	putLabel(behind)
	ended = ended && hasDefault && !hasBreak
	breakLabel = oldBreak
	hasBreak = oldHas
	return ended
}

func caseValues(slot int, t int, nextCase int) {
	body := newLabel()
	for {
		next()
		expression()
		toValue()
		instruction(iPush, 0, 0, 0)
		left := xType
		instruction(iLoad64, 0, 7, slot)
		valueOf(t)
		operate(iEqual, left)
		if !is(',') {
			break
		}
		other := newLabel()
		jumpIfZero(other)
		jump(body)
		putLabel(other)
	}
	jumpIfZero(nextCase)
	putLabel(body)
}

func returnStatement() {
	if resultType != tNone {
		expression()
		toValue()
		assignable(resultType)
	}
	jump(returnLabel)
}

func statement() bool { // true if what stands behind it is never reached
	word := 0
	if kind == tokenName {
		word = value
	}
	ended := false
	switch word {
	case wVar:
		next()
		localVariables()
	case wIf:
		next()
		ended = ifStatement()
	case wFor:
		next()
		ended = forStatement()
	case wSwitch:
		next()
		ended = switchStatement()
	case wBreak:
		next()
		hasBreak = true
		jump(breakLabel)
	case wContinue:
		next()
		jump(continueLabel)
	case wReturn:
		next()
		returnStatement()
		ended = true
	default:
		if is('{') {
			ended = block()
		} else {
			simpleStatement()
		}
	}
	if !is('}') {
		expect(';')
	}
	return ended
}

// ------ Program

func writeChecks() {
	for i := 0; i < checks; i++ {
		putLabel(int(checkLabel[i]))
		instruction(iSet, 3, 0, int(checkLine[i]))
		flush()
		out("call x_outside\n")
	}
	checks = 0
}

func writeTexts(first int) {
	for i := first; i < texts; i++ {
		out(":d")
		outHex(i)
		put_byte(10)
		for j := 0; j < int(textSize[i]); j++ {
			c := int(text[int(textFirst[i])+j])
			outDigit(c >> 4)
			outDigit(c & 15)
			put_byte(' ')
		}
		out("00\n")
	}
}

func signature(function int, class int) { // the arguments become symbols of this class
	last := function
	words := 0
	first := symbols + 1
	expect('(')
	for !take(')') {
		s := newSymbol(takeName(), class, 0)
		t := readType()
		if !isPairType(t) && !isScalar(t) {
			fail("an array is passed as a slice")
		}
		symType[s] = int32(t)
		symNext[last] = int32(s)
		last = s
		words++
		if isPairType(t) {
			words++
		}
		if !is(')') {
			expect(',')
		}
	}
	for s := first; s <= symbols; s++ { // the last word stands at t7 + 16
		words--
		if isPairType(int(symType[s])) {
			words--
		}
		symPlace[s] = int32(16 + 8*words)
	}
	symType[function] = 0
	if !is('{') {
		t := readType()
		if !isScalar(t) {
			fail("in this subset a result is a single value")
		}
		symType[function] = int32(t)
	}
}

func functionBody(s int) {
	at = int(symPlace[s])
	line = int(symBefore[s])
	kind = '{' + 256
	next()
	count := symbols
	arguments := newSymbol(0, aField, 0)
	signature(arguments, aLocal)
	resultType = int(symType[arguments])
	frame = 0
	firstText := texts
	body := newLabel()
	returnLabel = newLabel()
	putLabel(body)
	ended := block()
	if resultType != tNone && !ended {
		fail("return is missing")
	}
	putLabel(returnLabel)
	out("stack_from t7\npop t7\nreturn\n:")
	outName(int(symName[s]))
	out("\npush t7\nstack_to t7\nreserve ")
	outHex(frame)
	put_byte(10)
	jump(body)
	writeChecks()
	writeTexts(firstText)
	leaveScope(count)
}

func constants() { // const NAME = value or const ( ... ) with iota
	if !take('(') {
		name := takeName()
		expect('=')
		s := newSymbol(name, aConstant, tUntyped)
		symPlace[s] = int32(constant())
		return
	}
	i := 0
	counting := false
	for !take(')') {
		s := newSymbol(takeName(), aConstant, tUntyped)
		if take('=') {
			counting = isWord(wIota)
			if counting {
				next()
			} else {
				symPlace[s] = int32(constant())
			}
		} else if !counting {
			fail("value expected")
		}
		if counting {
			symPlace[s] = int32(i)
		}
		i++
		expect(';')
	}
}

func globalVariables() {
	first := newSymbol(takeName(), aGlobal, 0)
	for take(',') {
		newSymbol(takeName(), aGlobal, 0)
	}
	end := symbols
	t := readType()
	if isPairType(t) {
		fail("strings and slices exist only as arguments")
	}
	for s := first; s <= end; s++ {
		globals = aligned(globals, t)
		symType[s] = int32(t)
		symPlace[s] = int32(globals)
		globals += int(typeSize[t])
	}
}

func skipBlock() {
	depth := 0
	for {
		if is('{') {
			depth++
		}
		if is('}') {
			depth--
			if depth == 0 {
				next()
				return
			}
		}
		if kind == tokenEnd {
			fail("} expected")
		}
		next()
	}
}

func function() { // only the arguments. The bodies follow when all functions are known
	name := takeName()
	s := newSymbol(name, aFunction, 0)
	symPlace[s] = int32(at - 1)
	symBefore[s] = int32(line)
	signature(s, aField)
	usedTexts := textBytes
	skipBlock()
	textBytes = usedTexts
}

func declaration() {
	word := 0
	if kind == tokenName {
		word = value
	}
	next()
	switch word {
	case wPackage:
		next()
	case wConst:
		constants()
	case wVar:
		globalVariables()
	case wType:
		s := newSymbol(takeName(), aType, 0)
		symType[s] = int32(readType())
	case wFunc:
		function()
	default:
		fail("declaration expected")
	}
	expect(';')
}

func enterWords(s string) { // in the order of the constants, a blank behind each
	place := maxSource - 300
	first := place
	for i := 0; i < len(s); i++ {
		source[place] = s[i]
		if s[i] == ' ' {
			findName(first, place-first)
			first = place + 1
		}
		place++
	}
}

func outsideFunction(s string, arguments int, result int) { // of the host
	place := maxSource - 150 + 20*symbols
	for i := 0; i < len(s); i++ {
		source[place+i] = s[i]
	}
	f := newSymbol(findName(place, len(s)), aFunction, result)
	if arguments == 1 {
		symNext[f] = int32(newSymbol(0, aField, tInt))
	}
	symPlace[f] = -1
}

func main() {
	c := get_byte()
	for c >= 0 {
		limit(length, maxSource-400)
		source[length] = byte(c)
		length++
		c = get_byte()
	}
	source[length] = 10
	line = 1
	globals = 512 // table of operations and memory of the runtime
	enterWords("package const var type func struct if else for switch case default break continue return iota len true false int int32 byte bool string ")
	names++ // wLast
	types = tString
	typeSize[tInt] = 8
	typeSize[tInt32] = 4
	typeSize[tByte] = 1
	typeSize[tBool] = 1
	typeSize[tString] = 16
	outsideFunction("get_byte", 0, tInt)
	outsideFunction("put_byte", 1, tNone)
	outsideFunction("put_error_byte", 1, tNone)
	outsideFunction("stop", 1, tNone)
	out("jump memory\n:start\ncall f_main\nset t0 0\nload64 t1 t6 0\nload64 t1 t1 20\ncall_address t1\n")
	kind = tokenEnd
	next()
	for kind != tokenEnd {
		declaration()
	}
	for s := 1; s <= symbols; s++ {
		if symClass[s] == aFunction && symPlace[s] >= 0 {
			functionBody(s)
		}
	}
	flush()
	out(":memory\ncopy t5 t0\nset t0 ")
	outHex(globals)
	out("\nload64 t1 t5 18\ncall_address t1\ncopy t6 t0\nstore64 t5 t6 0\njump start\n")
	stop(0)
}
