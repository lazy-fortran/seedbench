--  ada1: translates a subset of Ada to A2, as F1 does with a subset of Fortran. Written in this subset.
--
--  In the subset: one main procedure with constants, types, variables, procedures and functions. Integer, Character, Boolean, String
--  as an argument, arrays, records, if, case, loops. Without: access types, packages, generics, exceptions, tasks, slices, nested
--  procedures below the first level. An array of unknown length exists only as an argument. Checked while the program runs: every
--  index, every division, and the range of Integer (32 bits) after + - *, as Ada demands.
--
--  The translated program: t6 = global variables, t7 = frame, values in t0, right side of an operator in t1. An array as an argument
--  is a pair: address in t0, length in t2. Arguments are pushed from left to right, 8 bytes each, a pair as address and length.
with Host; use Host;

procedure Ada1 is

   Max_Source  : constant := 1000000;
   Max_Names   : constant := 20000;
   Max_Symbols : constant := 20000;
   Max_Hashes  : constant := 16384;
   Max_Texts   : constant := 100000;
   Window      : constant := 6;

   --  Tokens. A character c is c + 256, two characters c and d are c + 256 + 256 * d
   At_End    : constant := 0;
   A_Number  : constant := 1;
   A_Text    : constant := 2;
   A_Name    : constant := 3;
   A_Letter  : constant := 4;

   --  Classes of symbols
   Global_Variable : constant := 1;
   Local_Variable  : constant := 2;
   A_Procedure     : constant := 3;
   A_Constant      : constant := 4;
   A_Type          : constant := 5;
   A_Field         : constant := 6;

   --  Types, and kinds of types
   No_Type     : constant := 0;
   T_Integer   : constant := 1;
   T_Character : constant := 2;
   T_Boolean   : constant := 3;
   T_Array     : constant := 4;
   T_Open      : constant := 5;
   T_Record    : constant := 6;

   --  Words in the order in which they are entered
   W_With      : constant := 1;
   W_Use       : constant := 2;
   W_Procedure : constant := 3;
   W_Function  : constant := 4;
   W_Is        : constant := 5;
   W_Begin     : constant := 6;
   W_End       : constant := 7;
   W_Constant  : constant := 8;
   W_Type      : constant := 9;
   W_Array     : constant := 10;
   W_Of        : constant := 11;
   W_Record    : constant := 12;
   W_Range     : constant := 13;
   W_In        : constant := 14;
   W_Out       : constant := 15;
   W_Return    : constant := 16;
   W_If        : constant := 17;
   W_Then      : constant := 18;
   W_Elsif     : constant := 19;
   W_Else      : constant := 20;
   W_Case      : constant := 21;
   W_When      : constant := 22;
   W_Others    : constant := 23;
   W_Loop      : constant := 24;
   W_While     : constant := 25;
   W_For       : constant := 26;
   W_Reverse   : constant := 27;
   W_Exit      : constant := 28;
   W_Null      : constant := 29;
   W_And       : constant := 30;
   W_Or        : constant := 31;
   W_Not       : constant := 32;
   W_Mod       : constant := 33;
   W_Rem       : constant := 34;
   W_True      : constant := 35;
   W_False     : constant := 36;
   W_Pos       : constant := 37;
   W_Val       : constant := 38;
   W_Length    : constant := 39;
   W_Last      : constant := 40;
   W_First     : constant := 41;
   W_Integer   : constant := 42;
   W_Character : constant := 43;
   W_Boolean   : constant := 44;
   W_String    : constant := 45;
   W_Positive  : constant := 46;

   --  Instructions of A2
   I_Set           : constant := 1;
   I_Copy          : constant := 2;
   I_Add           : constant := 3;
   I_Subtract      : constant := 4;
   I_Multiply      : constant := 5;
   I_Divide        : constant := 6;
   I_Remainder     : constant := 7;
   I_And           : constant := 8;
   I_Or            : constant := 9;
   I_Equal         : constant := 10;
   I_Not_Equal     : constant := 11;
   I_Less          : constant := 12;
   I_Less_Equal    : constant := 13;
   I_Greater       : constant := 14;
   I_Greater_Equal : constant := 15;
   I_Add_Number    : constant := 16;
   I_Load8         : constant := 17;
   I_Load32        : constant := 18;
   I_Load64        : constant := 19;
   I_Store8        : constant := 20;
   I_Store32       : constant := 21;
   I_Store64       : constant := 22;
   I_Push          : constant := 23;
   I_Pop           : constant := 24;
   I_Address       : constant := 25;

   type Source_Text is array (1 .. Max_Source) of Character;
   type Text_Buffer is array (1 .. Max_Texts) of Character;
   type Name_Numbers is array (1 .. Max_Names) of Integer;
   type Symbol_Numbers is array (1 .. Max_Symbols) of Integer;
   type Hash_Numbers is array (0 .. Max_Hashes) of Integer;
   type Window_Numbers is array (1 .. Window) of Integer;

   Source      : Source_Text;
   Length      : Integer := 0;
   At_Place    : Integer := 1;
   Line        : Integer := 1;
   Name_Place  : Name_Numbers;
   Name_Length : Name_Numbers;
   Name_Next   : Name_Numbers;
   Name_Symbol : Name_Numbers;
   Hash_Name   : Hash_Numbers;
   Names       : Integer := 0;

   Symbols  : Integer := 0;
   S_Name   : Symbol_Numbers;
   S_Class  : Symbol_Numbers;
   S_Type   : Symbol_Numbers;
   S_Place  : Symbol_Numbers;
   S_Next   : Symbol_Numbers;
   S_Before : Symbol_Numbers;
   S_Fixed  : Symbol_Numbers;       --  1: an argument or variable of a loop, not to be changed

   Types     : Integer := 0;
   T_Kind    : Symbol_Numbers;
   T_Element : Symbol_Numbers;
   T_Low     : Symbol_Numbers;
   T_Count   : Symbol_Numbers;
   T_Size    : Symbol_Numbers;
   T_Field   : Symbol_Numbers;
   String_Type : Integer := 0;

   Kind        : Integer := 0;      --  present token
   Value       : Integer := 0;
   Text_Length : Integer := 0;
   After_Name  : Boolean := False;
   Text        : Text_Buffer;
   Texts       : Integer := 0;
   Texts_Written : Integer := 0;
   Text_Bytes  : Integer := 0;
   Text_First  : Symbol_Numbers;
   Text_Size   : Symbol_Numbers;

   X_Place    : Boolean := False;   --  expression: a place, or a value in t0
   X_Fixed    : Integer := 0;
   X_Type     : Integer := 0;
   X_Base     : Integer := 0;
   X_Distance : Integer := 0;

   Globals      : Integer := 512;   --  behind the table of operations and the memory of the runtime
   Frame        : Integer := 0;
   Labels       : Integer := 0;
   Return_Label : Integer := 0;
   Exit_Label   : Integer := 0;
   Result_Type  : Integer := 0;
   Waiting      : Integer := 0;
   Op_Of        : Window_Numbers;
   A_Of         : Window_Numbers;
   B_Of         : Window_Numbers;
   N_Of         : Window_Numbers;
   Checks       : Integer := 0;
   Word_Place   : Integer := Max_Source - 500;
   Check_Line   : Symbol_Numbers;
   Check_Label  : Symbol_Numbers;
   C            : Integer := 0;

   procedure Say (S : String) is
   begin
      for I in S'Range loop
         Put_Error_Byte (Character'Pos (S (I)));
      end loop;
   end Say;

   procedure Say_Number (N : Integer) is
   begin
      if N > 9 then
         Say_Number (N / 10);
      end if;
      Put_Error_Byte (48 + N mod 10);
   end Say_Number;

   procedure Fail (S : String) is
      I : Integer := At_Place;
   begin
      Say ("line ");
      Say_Number (Line);
      Say (": ");
      Say (S);
      Say (", near: ");
      while I <= Length and then Character'Pos (Source (I)) /= 10 loop
         Put_Error_Byte (Character'Pos (Source (I)));
         I := I + 1;
      end loop;
      Put_Error_Byte (10);
      Stop (1);
   end Fail;

   procedure Limit (N : Integer; Most : Integer) is
   begin
      if N >= Most then
         Fail ("program too large");
      end if;
   end Limit;

   --  ------ Output

   procedure Out_Text (S : String) is
   begin
      for I in S'Range loop
         Put_Byte (Character'Pos (S (I)));
      end loop;
   end Out_Text;

   procedure Out_Line (S : String) is
   begin
      Out_Text (S);
      Put_Byte (10);
   end Out_Line;

   procedure Out_Digit (D : Integer) is
   begin
      if D > 9 then
         Put_Byte (87 + D);
      else
         Put_Byte (48 + D);
      end if;
   end Out_Digit;

   procedure Out_Hex (N : Integer) is     --  not negative
   begin
      if N > 15 then
         Out_Hex (N / 16);
      end if;
      Out_Digit (N mod 16);
   end Out_Hex;

   procedure Out_Signed (N : Integer; Wide : Boolean) is     --  as 32 or 64 bits
      Rest : Integer := N;
      Part : Integer := 268435456;
   begin
      if N >= 0 then
         Out_Hex (N);
      else
         if Wide then
            Out_Text ("ffffffff");
         end if;
         Rest := -(N + 1);
         while Part > 0 loop
            Out_Digit (15 - Rest / Part);
            Rest := Rest mod Part;
            Part := Part / 16;
         end loop;
      end if;
   end Out_Signed;

   procedure Out_Register (R : Integer) is
   begin
      Out_Text (" t");
      Put_Byte (48 + R);
   end Out_Register;

   procedure Out_Label (N : Integer) is
   begin
      Out_Text (" l");
      Out_Hex (N);
   end Out_Label;

   function Lower (Ch : Character) return Character is
   begin
      if Ch >= 'A' and then Ch <= 'Z' then
         return Character'Val (Character'Pos (Ch) + 32);
      end if;
      return Ch;
   end Lower;

   procedure Out_Name (Name : Integer) is
   begin
      Out_Text ("f_");
      for I in 0 .. Name_Length (Name) - 1 loop
         Put_Byte (Character'Pos (Lower (Source (Name_Place (Name) + I))));
      end loop;
   end Out_Name;

   procedure Out_Op (Op : Integer) is
   begin
      case Op is
         when I_Set => Out_Text ("set");
         when I_Copy => Out_Text ("copy");
         when I_Add => Out_Text ("add");
         when I_Subtract => Out_Text ("subtract");
         when I_Multiply => Out_Text ("multiply");
         when I_Divide => Out_Text ("divide");
         when I_Remainder => Out_Text ("remainder");
         when I_And => Out_Text ("and");
         when I_Or => Out_Text ("or");
         when I_Add_Number => Out_Text ("add_number");
         when I_Load8 => Out_Text ("load8");
         when I_Load32 => Out_Text ("load32");
         when I_Load64 => Out_Text ("load64");
         when I_Store8 => Out_Text ("store8");
         when I_Store32 => Out_Text ("store32");
         when I_Store64 => Out_Text ("store64");
         when I_Push => Out_Text ("push");
         when I_Pop => Out_Text ("pop");
         when I_Address => Out_Text ("address");
         when others => Fail ("instruction");
      end case;
   end Out_Op;

   procedure Out_Comparison (Op : Integer) is
   begin
      case Op is
         when I_Equal | I_Not_Equal => Out_Line ("equal t0 t1");
         when I_Less | I_Greater_Equal => Out_Line ("less t0 t1");
         when others =>
            Out_Line ("less t1 t0");
            Out_Line ("copy t0 t1");
      end case;
      if Op = I_Not_Equal or else Op = I_Less_Equal or else Op = I_Greater_Equal then
         Out_Line ("set t1 1");
         Out_Line ("xor t0 t1");
      end if;
   end Out_Comparison;

   procedure Out_Instruction (I : Integer) is
      Op : constant Integer := Op_Of (I);
   begin
      if Op >= I_Equal and then Op <= I_Greater_Equal then
         Out_Comparison (Op);
         return;
      end if;
      Out_Op (Op);
      Out_Register (A_Of (I));
      if (Op >= I_Copy and then Op <= I_Or) or else (Op >= I_Load8 and then Op <= I_Store64) then
         Out_Register (B_Of (I));
      end if;
      if Op = I_Address then
         Out_Text (" d");
         Out_Hex (N_Of (I));
      end if;
      if Op = I_Set or else (Op >= I_Add_Number and then Op <= I_Store64) then
         Put_Byte (32);
         Out_Signed (N_Of (I), Op = I_Set);
      end if;
      Put_Byte (10);
   end Out_Instruction;

   procedure Flush is
   begin
      for I in 1 .. Waiting loop
         Out_Instruction (I);
      end loop;
      Waiting := 0;
   end Flush;

   procedure Move_Waiting (From : Integer; To : Integer) is
   begin
      Op_Of (To) := Op_Of (From);
      A_Of (To) := A_Of (From);
      B_Of (To) := B_Of (From);
      N_Of (To) := N_Of (From);
   end Move_Waiting;

   function Last_Sets (R : Integer) return Boolean is     --  the last instruction puts a constant into register r
   begin
      return Waiting > 0 and then Op_Of (Waiting) = I_Set and then A_Of (Waiting) = R;
   end Last_Sets;

   procedure Instruction (Op : Integer; A : Integer; B : Integer; N : Integer) is
   begin
      if A = 0 and then B = 1 and then (Op = I_Add or else Op = I_Subtract) then
         if Last_Sets (1) then     --  a constant on the right
            Op_Of (Waiting) := I_Add_Number;
            A_Of (Waiting) := 0;
            if Op = I_Subtract then
               N_Of (Waiting) := -N_Of (Waiting);
            end if;
            return;
         end if;
      end if;
      if Waiting = Window then
         Out_Instruction (1);
         Waiting := Window - 1;
         for I in 1 .. Waiting loop
            Move_Waiting (I + 1, I);
         end loop;
      end if;
      Waiting := Waiting + 1;
      Op_Of (Waiting) := Op;
      A_Of (Waiting) := A;
      B_Of (Waiting) := B;
      N_Of (Waiting) := N;
   end Instruction;

   --  A value was pushed, another one computed in t0: first to t0, second to t1. No push if the second one is simple
   procedure Take_Left is
      Op : Integer := 0;
   begin
      if Waiting > 1 then
         Op := Op_Of (Waiting);
         if Op_Of (Waiting - 1) = I_Push and then A_Of (Waiting - 1) = 0 and then A_Of (Waiting) = 0
           and then (Op = I_Set or else (Op >= I_Load8 and then Op <= I_Load64 and then B_Of (Waiting) >= 6))
         then
            Move_Waiting (Waiting, Waiting - 1);
            Waiting := Waiting - 1;
            A_Of (Waiting) := 1;
            return;
         end if;
      end if;
      Instruction (I_Copy, 1, 0, 0);
      Instruction (I_Pop, 0, 0, 0);
   end Take_Left;

   function New_Label return Integer is
   begin
      Labels := Labels + 1;
      return Labels;
   end New_Label;

   procedure Put_Label (Label : Integer) is
   begin
      Flush;
      Out_Text (":l");
      Out_Hex (Label);
      Put_Byte (10);
   end Put_Label;

   procedure Line_With_Label (S : String; Label : Integer) is
   begin
      Flush;
      Out_Text (S);
      Out_Label (Label);
      Put_Byte (10);
   end Line_With_Label;

   procedure Jump (Label : Integer) is
   begin
      Line_With_Label ("jump", Label);
   end Jump;

   procedure Jump_If_False (Label : Integer) is
      Op : Integer := 0;
   begin
      if Waiting > 0 then
         Op := Op_Of (Waiting);
      end if;
      if Op >= I_Equal and then Op <= I_Greater_Equal then
         Waiting := Waiting - 1;
      end if;
      case Op is
         when I_Equal => Line_With_Label ("jump_not_equal t0 t1", Label);
         when I_Not_Equal => Line_With_Label ("jump_equal t0 t1", Label);
         when I_Less => Line_With_Label ("jump_less_equal t1 t0", Label);
         when I_Less_Equal => Line_With_Label ("jump_less t1 t0", Label);
         when I_Greater => Line_With_Label ("jump_less_equal t0 t1", Label);
         when I_Greater_Equal => Line_With_Label ("jump_less t0 t1", Label);
         when others => Line_With_Label ("jump_is t0 0", Label);
      end case;
   end Jump_If_False;

   --  ------ Tokens

   function Is_Letter (Ch : Character) return Boolean is
   begin
      return (Ch >= 'a' and then Ch <= 'z') or else (Ch >= 'A' and then Ch <= 'Z') or else Ch = '_';
   end Is_Letter;

   function Is_Digit (Ch : Character) return Boolean is
   begin
      return Ch >= '0' and then Ch <= '9';
   end Is_Digit;

   function Same (A : Integer; B : Integer; Count : Integer) return Boolean is
   begin
      for I in 0 .. Count - 1 loop
         if Lower (Source (A + I)) /= Lower (Source (B + I)) then
            return False;
         end if;
      end loop;
      return True;
   end Same;

   --  The same number for the same name, in capital or small letters
   function Find_Name (Place : Integer; Count : Integer) return Integer is
      Hash : Integer := 0;
      Name : Integer := 0;
   begin
      for I in 0 .. Count - 1 loop
         Hash := (Hash * 31 + Character'Pos (Lower (Source (Place + I)))) mod Max_Hashes;
      end loop;
      Name := Hash_Name (Hash);
      while Name /= 0 loop
         if Name_Length (Name) = Count and then Same (Name_Place (Name), Place, Count) then
            return Name;
         end if;
         Name := Name_Next (Name);
      end loop;
      Names := Names + 1;
      Limit (Names, Max_Names);
      Name_Place (Names) := Place;
      Name_Length (Names) := Count;
      Name_Next (Names) := Hash_Name (Hash);
      Hash_Name (Hash) := Names;
      return Names;
   end Find_Name;

   procedure Skip is     --  blanks and comments
      Ch : Character := ' ';
   begin
      while At_Place <= Length loop
         Ch := Source (At_Place);
         if Ch = '-' and then Source (At_Place + 1) = '-' then
            while Character'Pos (Source (At_Place)) /= 10 loop
               At_Place := At_Place + 1;
            end loop;
         elsif Character'Pos (Ch) <= 32 then
            if Character'Pos (Ch) = 10 then
               Line := Line + 1;
            end if;
            At_Place := At_Place + 1;
         else
            return;
         end if;
      end loop;
   end Skip;

   procedure Read_Text is     --  "" inside is one "
   begin
      Kind := A_Text;
      Value := Text_Bytes + 1;
      loop
         At_Place := At_Place + 1;
         if Source (At_Place) = '"' then
            At_Place := At_Place + 1;
            exit when Source (At_Place) /= '"';
         end if;
         Text_Bytes := Text_Bytes + 1;
         Limit (Text_Bytes, Max_Texts);
         Text (Text_Bytes) := Source (At_Place);
      end loop;
      Text_Length := Text_Bytes - Value + 1;
   end Read_Text;

   function Is_Pair (Ch : Character; D : Character) return Boolean is     --  two characters that are one token
   begin
      if D = '=' then
         return Ch = ':' or else Ch = '/' or else Ch = '<' or else Ch = '>';
      end if;
      return (Ch = '.' and then D = '.') or else (Ch = '=' and then D = '>') or else (Ch = '<' and then D = '>');
   end Is_Pair;

   procedure Next is
      Ch    : Character := ' ';
      First : Integer := 0;
   begin
      Skip;
      Kind := At_End;
      Value := 0;
      if At_Place > Length then
         return;
      end if;
      Ch := Source (At_Place);
      First := At_Place;
      if Is_Letter (Ch) then
         while Is_Letter (Source (At_Place)) or else Is_Digit (Source (At_Place)) loop
            At_Place := At_Place + 1;
         end loop;
         Value := Find_Name (First, At_Place - First);
         Kind := A_Name;
         After_Name := Value >= W_Pos;     --  behind a name ' starts an attribute, elsewhere a character
         return;
      end if;
      if Is_Digit (Ch) then
         Kind := A_Number;
         while Is_Digit (Source (At_Place)) loop
            Value := Value * 10 + (Character'Pos (Source (At_Place)) - 48);
            At_Place := At_Place + 1;
         end loop;
      elsif Ch = '"' then
         Read_Text;
      elsif Character'Pos (Ch) = 39 and then not After_Name then
         Kind := A_Letter;
         Value := Character'Pos (Source (At_Place + 1));
         At_Place := At_Place + 3;
      else
         At_Place := At_Place + 1;
         Kind := Character'Pos (Ch) + 256;
         if Is_Pair (Ch, Source (At_Place)) then
            Kind := Kind + 256 * Character'Pos (Source (At_Place));
            At_Place := At_Place + 1;
         end if;
      end if;
      After_Name := Ch = ')';
   end Next;

   function Is_Char (Ch : Character) return Boolean is
   begin
      return Kind = Character'Pos (Ch) + 256;
   end Is_Char;

   function Is_Two (Ch : Character; D : Character) return Boolean is
   begin
      return Kind = Character'Pos (Ch) + 256 + 256 * Character'Pos (D);
   end Is_Two;

   function Is_Word (Word : Integer) return Boolean is
   begin
      return Kind = A_Name and then Value = Word;
   end Is_Word;

   procedure Expect (Ch : Character) is
   begin
      if not Is_Char (Ch) then
         Say ("missing: ");
         Put_Error_Byte (Character'Pos (Ch));
         Put_Error_Byte (10);
         Fail ("syntax");
      end if;
      Next;
   end Expect;

   procedure Expect_Two (Ch : Character; D : Character) is
   begin
      if not Is_Two (Ch, D) then
         Fail ("syntax");
      end if;
      Next;
   end Expect_Two;

   procedure Expect_Word (Word : Integer) is
   begin
      if not Is_Word (Word) then
         Say ("missing: ");
         for I in 0 .. Name_Length (Word) - 1 loop
            Put_Error_Byte (Character'Pos (Source (Name_Place (Word) + I)));
         end loop;
         Put_Error_Byte (10);
         Fail ("syntax");
      end if;
      Next;
   end Expect_Word;

   function New_Name return Integer is
      Name : constant Integer := Value;
   begin
      if Kind /= A_Name or else (Name <= W_Positive and then (Name < W_Pos or else Name > W_First)) then
         Fail ("name expected");
      end if;
      Next;
      return Name;
   end New_Name;

   --  ------ Symbols and types

   procedure New_Symbol (Name : Integer; Class : Integer; T : Integer) is
   begin
      Symbols := Symbols + 1;
      Limit (Symbols, Max_Symbols);
      S_Name (Symbols) := Name;
      S_Class (Symbols) := Class;
      S_Type (Symbols) := T;
      S_Place (Symbols) := 0;
      S_Next (Symbols) := 0;
      S_Before (Symbols) := 0;
      S_Fixed (Symbols) := 0;
      if Class /= A_Field and then Name /= 0 then
         S_Before (Symbols) := Name_Symbol (Name);
         Name_Symbol (Name) := Symbols;
      end if;
   end New_Symbol;

   procedure Leave_Scope (Count : Integer) is     --  the variables behind this number are no longer known
   begin
      for S in reverse Count + 1 .. Symbols loop
         if S_Class (S) = Local_Variable and then S_Name (S) /= 0 then
            Name_Symbol (S_Name (S)) := S_Before (S);
         end if;
      end loop;
   end Leave_Scope;

   procedure New_Type (New_Kind : Integer; Element : Integer; Low : Integer; Count : Integer; Size : Integer) is
   begin
      Types := Types + 1;
      Limit (Types, Max_Symbols);
      T_Kind (Types) := New_Kind;
      T_Element (Types) := Element;
      T_Low (Types) := Low;
      T_Count (Types) := Count;
      T_Size (Types) := Size;
      T_Field (Types) := 0;
   end New_Type;

   function Aligned (N : Integer; T : Integer) return Integer is
      Size : Integer := T_Size (T);
   begin
      if Size > 4 then
         Size := 8;
      end if;
      return (N + Size - 1) / Size * Size;
   end Aligned;

   function Simple_Constant return Integer is
      N : Integer := Value;
      S : Integer := 0;
   begin
      if Is_Char ('-') then
         Next;
         return -Simple_Constant;
      end if;
      if Kind = A_Name then
         S := Name_Symbol (Value);
         if S = 0 or else S_Class (S) /= A_Constant then
            Fail ("constant expected");
         end if;
         N := S_Place (S);
      elsif Kind /= A_Number and then Kind /= A_Letter then
         Fail ("constant expected");
      end if;
      Next;
      return N;
   end Simple_Constant;

   function Constant_Value return Integer is     --  at most one operator, enough for the length of an array
      N : constant Integer := Simple_Constant;
   begin
      if Is_Char ('*') then
         Next;
         return N * Simple_Constant;
      end if;
      if Is_Char ('+') then
         Next;
         return N + Simple_Constant;
      end if;
      if Is_Char ('-') then
         Next;
         return N - Simple_Constant;
      end if;
      return N;
   end Constant_Value;

   function With_Length (T : Integer) return Integer is     --  Name (1 .. N): the type of a variable that fits an argument of type T
      High : Integer := 0;
   begin
      Next;
      if Constant_Value /= 1 then
         Fail ("in this subset the first index is 1");
      end if;
      Expect_Two ('.', '.');
      High := Constant_Value;
      if High < 1 then
         Fail ("array without elements");
      end if;
      Expect (')');
      New_Type (T_Array, T_Element (T), 1, High, High * T_Size (T_Element (T)));
      T_Field (Types) := T;
      return Types;
   end With_Length;

   function Read_Type return Integer is     --  the name of a type
      Word : constant Integer := Value;
      S    : Integer := 0;
   begin
      if Kind /= A_Name then
         Fail ("type expected");
      end if;
      Next;
      case Word is
         when W_Integer | W_Positive => return T_Integer;
         when W_Character => return T_Character;
         when W_Boolean => return T_Boolean;
         when W_String =>
            if Is_Char ('(') then
               return With_Length (String_Type);
            end if;
            return String_Type;
         when others => S := Name_Symbol (Word);
      end case;
      if S = 0 or else S_Class (S) /= A_Type then
         Fail ("type expected");
      end if;
      if T_Kind (S_Type (S)) = T_Open and then Is_Char ('(') then
         return With_Length (S_Type (S));
      end if;
      return S_Type (S);
   end Read_Type;

   function Is_Scalar (T : Integer) return Boolean is
   begin
      return T >= T_Integer and then T <= T_Boolean;
   end Is_Scalar;

   procedure Record_Type is
      Size  : Integer := 0;
      Last  : Integer := 0;
      First : Integer := 0;
      T     : Integer := 0;
      Of_T  : Integer := 0;
   begin
      New_Type (T_Record, 0, 0, 0, 0);
      T := Types;
      while not Is_Word (W_End) loop
         First := Symbols + 1;
         New_Symbol (New_Name, A_Field, 0);
         while Is_Char (',') loop
            Next;
            New_Symbol (New_Name, A_Field, 0);
         end loop;
         Expect (':');
         Of_T := Read_Type;
         if T_Kind (Of_T) = T_Open then
            Fail ("an array of unknown length is only an argument");
         end if;
         for F in First .. Symbols loop
            Size := Aligned (Size, Of_T);
            S_Type (F) := Of_T;
            S_Place (F) := Size;
            Size := Size + T_Size (Of_T);
            if Last = 0 then
               T_Field (T) := F;
            else
               S_Next (Last) := F;
            end if;
            Last := F;
         end loop;
         Expect (';');
      end loop;
      Next;
      Expect_Word (W_Record);
      T_Size (T) := (Size + 7) / 8 * 8;
   end Record_Type;

   procedure Type_Declaration is     --  behind the word type
      Name : constant Integer := New_Name;
      Low  : Integer := 0;
      High : Integer := 0;
      Of_T : Integer := 0;
   begin
      Expect_Word (W_Is);
      if Is_Word (W_Record) then
         Next;
         Record_Type;
      else
         Expect_Word (W_Array);
         Expect ('(');
         if Is_Word (W_Positive) then
            Next;
            Expect_Word (W_Range);
            Expect_Two ('<', '>');
         else
            Low := Constant_Value;
            Expect_Two ('.', '.');
            High := Constant_Value;
            if High < Low then
               Fail ("array without elements");
            end if;
         end if;
         Expect (')');
         Expect_Word (W_Of);
         Of_T := Read_Type;
         if T_Kind (Of_T) = T_Open then
            Fail ("an array of unknown length is only an argument");
         end if;
         if High = 0 and then Low = 0 then
            New_Type (T_Open, Of_T, 1, 0, 16);
         else
            New_Type (T_Array, Of_T, Low, High - Low + 1, (High - Low + 1) * T_Size (Of_T));
         end if;
      end if;
      Expect (';');
      New_Symbol (Name, A_Type, Types);
   end Type_Declaration;

   --  ------ Expressions

   procedure Expression;

   procedure Value_Of (T : Integer) is
   begin
      X_Place := False;
      X_Type := T;
   end Value_Of;

   procedure Load (R : Integer; T : Integer; Base : Integer; Distance : Integer) is
   begin
      if T = T_Integer then
         Instruction (I_Load32, R, Base, Distance);
      else
         Instruction (I_Load8, R, Base, Distance);
      end if;
   end Load;

   procedure Store (T : Integer; Base : Integer; Distance : Integer) is
   begin
      if T = T_Integer then
         Instruction (I_Store32, 0, Base, Distance);
      else
         Instruction (I_Store8, 0, Base, Distance);
      end if;
   end Store;

   procedure To_Value is     --  an array becomes a pair
   begin
      if not X_Place then
         return;
      end if;
      if Is_Scalar (X_Type) then
         Load (0, X_Type, X_Base, X_Distance);
      elsif T_Kind (X_Type) = T_Open then
         Instruction (I_Load64, 2, X_Base, X_Distance);
         Instruction (I_Load64, 0, X_Base, X_Distance + 8);
      elsif T_Kind (X_Type) = T_Array then
         if X_Base /= 0 then
            Instruction (I_Copy, 0, X_Base, 0);
         end if;
         Instruction (I_Add_Number, 0, 0, X_Distance);
         Instruction (I_Set, 2, 0, T_Count (X_Type));
      else
         Fail ("a record has no value here");
      end if;
      X_Place := False;
   end To_Value;

   function New_Check return Integer is
   begin
      if Checks > 0 then
         if Check_Line (Checks) = Line then
            return Check_Label (Checks);
         end if;
      end if;
      Checks := Checks + 1;
      Limit (Checks, Max_Symbols);
      Check_Line (Checks) := Line;
      Check_Label (Checks) := New_Label;
      return Labels;
   end New_Check;

   procedure Scale (Size : Integer) is
   begin
      if Size > 1 then
         Instruction (I_Set, 1, 0, Size);
         Instruction (I_Multiply, 0, 1, 0);
      end if;
   end Scale;

   procedure Expect_Type (T : Integer) is
   begin
      To_Value;
      if X_Type /= T then
         Fail ("wrong type");
      end if;
   end Expect_Type;

   procedure Element is     --  (index) behind an array
      Base     : Integer := X_Base;
      Distance : Integer := X_Distance;
      T        : constant Integer := X_Type;
      Fixed    : constant Integer := X_Fixed;
      Of_T     : constant Integer := T_Element (T);
   begin
      if Base = 0 then
         Instruction (I_Push, 0, 0, 0);
      end if;
      Expression;
      Expect_Type (T_Integer);
      Expect (')');
      X_Place := True;
      X_Type := Of_T;
      X_Fixed := Fixed;
      if Last_Sets (0) and then T_Kind (T) = T_Array and then Base > 0 then
         if N_Of (Waiting) < T_Low (T) or else N_Of (Waiting) >= T_Low (T) + T_Count (T) then
            Fail ("index outside the array");
         end if;
         X_Distance := Distance + (N_Of (Waiting) - T_Low (T)) * T_Size (Of_T);
         X_Base := Base;
         Waiting := Waiting - 1;
         return;
      end if;
      if T_Low (T) /= 0 then
         Instruction (I_Add_Number, 0, 0, -T_Low (T));
      end if;
      if Base = 0 then
         Instruction (I_Pop, 3, 0, 0);
         Base := 3;
      end if;
      if T_Kind (T) = T_Open then
         Instruction (I_Load64, 1, Base, Distance);
      else
         Instruction (I_Set, 1, 0, T_Count (T));
      end if;
      Line_With_Label ("jump_outside t0 t1", New_Check);
      Scale (T_Size (Of_T));
      if T_Kind (T) = T_Open then
         Instruction (I_Load64, 1, Base, Distance + 8);
         Instruction (I_Add, 0, 1, 0);
         Distance := 0;
      else
         Instruction (I_Add, 0, Base, 0);
      end if;
      X_Base := 0;
      X_Distance := Distance;
   end Element;

   procedure Field is
      F : Integer := T_Field (X_Type);
   begin
      if not X_Place or else T_Kind (X_Type) /= T_Record then
         Fail ("no record");
      end if;
      while F /= 0 loop
         exit when S_Name (F) = Value;
         F := S_Next (F);
      end loop;
      if F = 0 then
         Fail ("unknown component");
      end if;
      Next;
      X_Type := S_Type (F);
      X_Distance := X_Distance + S_Place (F);
   end Field;

   procedure Argument (S : Integer) is
      T : constant Integer := S_Type (S);
   begin
      Expression;
      if S_Fixed (S) = 0 and then (not X_Place or else X_Fixed = 1) then
         Fail ("a variable is expected");
      end if;
      To_Value;
      if X_Type /= T and then (X_Type = No_Type or else T_Kind (X_Type) /= T_Array or else T_Field (X_Type) /= T) then
         Fail ("wrong type");
      end if;
      Instruction (I_Push, 0, 0, 0);
      if T_Kind (T) = T_Open then
         Instruction (I_Push, 2, 0, 0);
      end if;
   end Argument;

   procedure Call (S : Integer) is
      A     : Integer := S_Next (S);
      Bytes : Integer := 0;
   begin
      if Is_Char ('(') then
         loop
            Next;
            if A = 0 then
               Fail ("too many arguments");
            end if;
            Argument (A);
            Bytes := Bytes + (T_Size (S_Type (A)) + 7) / 8 * 8;
            A := S_Next (A);
            exit when not Is_Char (',');
         end loop;
         Expect (')');
      end if;
      if A /= 0 then
         Fail ("argument missing");
      end if;
      Flush;
      Out_Text ("call ");
      Out_Name (S_Name (S));
      Put_Byte (10);
      if Bytes > 0 then
         Out_Text ("drop ");
         Out_Hex (Bytes);
         Put_Byte (10);
      end if;
      Value_Of (S_Type (S));
   end Call;

   procedure Attribute is     --  behind an array and '
      Word : constant Integer := Value;
   begin
      if not X_Place or else X_Type <= T_Boolean or else T_Kind (X_Type) = T_Record then
         Fail ("no array");
      end if;
      Next;
      if Word = W_First then
         Instruction (I_Set, 0, 0, T_Low (X_Type));
      else
         if T_Kind (X_Type) = T_Open then
            Instruction (I_Load64, 0, X_Base, X_Distance);
         elsif Word = W_Last then
            Instruction (I_Set, 0, 0, T_Low (X_Type) + T_Count (X_Type) - 1);
         else
            Instruction (I_Set, 0, 0, T_Count (X_Type));
         end if;
         if Word /= W_Last and then Word /= W_Length then
            Fail ("unknown attribute");
         end if;
      end if;
      Value_Of (T_Integer);
   end Attribute;

   procedure Conversion is     --  Character'Pos (...) and Character'Val (...)
      Word : Integer := 0;
   begin
      Next;
      Expect (''');
      Word := Value;
      Next;
      Expect ('(');
      Expression;
      if Word = W_Pos then
         Expect_Type (T_Character);
         Value_Of (T_Integer);
      elsif Word = W_Val then
         Expect_Type (T_Integer);
         Instruction (I_Set, 1, 0, 256);
         Line_With_Label ("jump_outside t0 t1", New_Check);
         Value_Of (T_Character);
      else
         Fail ("unknown attribute");
      end if;
      Expect (')');
   end Conversion;

   procedure Named (S : Integer) is
   begin
      if S = 0 then
         Fail ("unknown name");
      end if;
      case S_Class (S) is
         when A_Constant =>
            Instruction (I_Set, 0, 0, S_Place (S));
            Value_Of (S_Type (S));
         when A_Procedure =>
            Call (S);
         when A_Type =>
            Fail ("a type has no value");
         when others =>
            X_Place := True;
            X_Type := S_Type (S);
            X_Fixed := S_Fixed (S);
            X_Distance := S_Place (S);
            X_Base := 7;
            if S_Class (S) = Global_Variable then
               X_Base := 6;
            end if;
      end case;
   end Named;

   procedure Primary is
      Name : Integer := 0;
   begin
      if Kind = A_Number or else Kind = A_Letter then
         Instruction (I_Set, 0, 0, Value);
         if Kind = A_Number then
            Value_Of (T_Integer);
         else
            Value_Of (T_Character);
         end if;
         Next;
      elsif Kind = A_Text then
         Texts := Texts + 1;
         Limit (Texts, Max_Symbols);
         Text_First (Texts) := Value;
         Text_Size (Texts) := Text_Length;
         Instruction (I_Address, 0, 0, Texts);
         Instruction (I_Set, 2, 0, Text_Length);
         Next;
         Value_Of (String_Type);
      elsif Is_Char ('(') then
         Next;
         Expression;
         To_Value;
         Expect (')');
      elsif Kind /= A_Name then
         Fail ("expression expected");
      elsif Is_Word (W_True) or else Is_Word (W_False) then
         Instruction (I_Set, 0, 0, W_False - Value);
         Next;
         Value_Of (T_Boolean);
      elsif Is_Word (W_Character) then
         Conversion;
      else
         Name := New_Name;
         Named (Name_Symbol (Name));
         while X_Place and then not Is_Scalar (X_Type) loop
            if Is_Char ('(') then
               Next;
               Element;
            elsif Is_Char ('.') then
               Next;
               Field;
            elsif Is_Char (''') then
               Next;
               Attribute;
            else
               exit;
            end if;
         end loop;
      end if;
   end Primary;

   procedure Check_Range is     --  the value in t0 is an Integer of 32 bits
   begin
      Instruction (I_Copy, 1, 0, 0);
      Instruction (I_Add_Number, 1, 0, 2147483647);
      Instruction (I_Add_Number, 1, 0, 1);
      Flush;
      Out_Line ("set t2 100000000");
      Line_With_Label ("jump_outside t1 t2", New_Check);
   end Check_Range;

   function Level return Integer is     --  of the operator that stands here, 0 if there is none
   begin
      if Is_Char ('*') or else Is_Char ('/') or else Is_Word (W_Mod) or else Is_Word (W_Rem) then
         return 4;
      end if;
      if Is_Char ('+') or else Is_Char ('-') then
         return 3;
      end if;
      if Is_Char ('=') or else Is_Char ('<') or else Is_Char ('>') or else Is_Two ('/', '=') or else Is_Two ('<', '=')
        or else Is_Two ('>', '=')
      then
         return 2;
      end if;
      if Is_Word (W_And) or else Is_Word (W_Or) then
         return 1;
      end if;
      return 0;
   end Level;

   function Operator return Integer is
      Op : Integer := I_Remainder;
   begin
      if Is_Char ('*') then
         Op := I_Multiply;
      elsif Is_Char ('/') then
         Op := I_Divide;
      elsif Is_Char ('+') then
         Op := I_Add;
      elsif Is_Char ('-') then
         Op := I_Subtract;
      elsif Is_Char ('=') then
         Op := I_Equal;
      elsif Is_Char ('<') then
         Op := I_Less;
      elsif Is_Char ('>') then
         Op := I_Greater;
      elsif Is_Two ('/', '=') then
         Op := I_Not_Equal;
      elsif Is_Two ('<', '=') then
         Op := I_Less_Equal;
      elsif Is_Two ('>', '=') then
         Op := I_Greater_Equal;
      elsif Is_Word (W_Mod) then
         Op := -I_Remainder;
      end if;
      Next;
      return Op;
   end Operator;

   --  mod has the sign of the right side: the remainder, and the right side added if the signs differ
   procedure Modulo is
      Behind  : constant Integer := New_Label;
      Is_Plus : constant Boolean := Last_Sets (1) and then N_Of (Waiting) > 0;
   begin
      Instruction (I_Remainder, 0, 1, 0);
      Flush;
      if Is_Plus then
         Out_Line ("set t2 0");
         Line_With_Label ("jump_less_equal t2 t0", Behind);
      else
         Line_With_Label ("jump_is t0 0", Behind);
         Out_Line ("copy t2 t0");
         Out_Line ("xor t2 t1");
         Out_Line ("set t3 0");
         Line_With_Label ("jump_less_equal t3 t2", Behind);
      end if;
      Out_Line ("add t0 t1");
      Put_Label (Behind);
   end Modulo;

   procedure Operate (Op : Integer; Left : Integer) is     --  left was pushed, the right value stands in t0
      Compares  : constant Boolean := Op >= I_Equal and then Op <= I_Greater_Equal;
      Any_Right : Boolean := False;
   begin
      if Left /= X_Type or else not Is_Scalar (Left) then
         Fail ("different types");
      end if;
      if not Compares and then Left /= T_Integer then
         Fail ("Integer expected");
      end if;
      Take_Left;
      if Op = I_Divide or else Op = I_Remainder or else Op < 0 then
         if not Last_Sets (1) or else N_Of (Waiting) = 0 then
            Any_Right := True;
            Line_With_Label ("jump_is t1 0", New_Check);
         end if;
      end if;
      if Op < 0 then
         Modulo;
      else
         Instruction (Op, 0, 1, 0);
      end if;
      if Op = I_Add or else Op = I_Subtract or else Op = I_Multiply or else (Op = I_Divide and then Any_Right) then
         Check_Range;
      end if;
      if Compares then
         Value_Of (T_Boolean);
      else
         Value_Of (T_Integer);
      end if;
   end Operate;

   procedure Factor is
   begin
      if Is_Word (W_Not) then
         Next;
         Primary;
         Expect_Type (T_Boolean);
         Instruction (I_Set, 1, 0, 0);
         Instruction (I_Equal, 0, 1, 0);
      else
         Primary;
      end if;
   end Factor;

   procedure Binary (Least : Integer) is     --  operators of level 2 to 4
      L    : Integer := 0;
      Op   : Integer := 0;
      Left : Integer := 0;
   begin
      if Is_Char ('-') and then Least < 4 then
         Next;
         Binary (4);
         Expect_Type (T_Integer);
         if Last_Sets (0) then
            N_Of (Waiting) := -N_Of (Waiting);
         else
            Instruction (I_Copy, 1, 0, 0);
            Instruction (I_Set, 0, 0, 0);
            Instruction (I_Subtract, 0, 1, 0);
            Check_Range;
         end if;
      else
         Factor;
      end if;
      L := Level;
      while L >= Least and then L > 1 loop
         To_Value;
         Left := X_Type;
         Op := Operator;
         Instruction (I_Push, 0, 0, 0);
         Binary (L + 1);
         To_Value;
         Operate (Op, Left);
         L := Level;
      end loop;
   end Binary;

   procedure Expression is     --  and then, or else: the second one only if the first one does not decide
      Word   : Integer := 0;
      Behind : Integer := 0;
      Second : Integer := 0;
   begin
      Binary (2);
      while Is_Word (W_And) or else Is_Word (W_Or) loop
         if Word /= 0 and then Value /= Word then
            Fail ("and beside or needs parentheses");
         end if;
         Word := Value;
         Next;
         Expect_Type (T_Boolean);
         Behind := New_Label;
         Second := New_Label;
         Jump_If_False (Second);
         if Word = W_And then
            Expect_Word (W_Then);
            Binary (2);
            Expect_Type (T_Boolean);
            Jump (Behind);
            Put_Label (Second);
            Instruction (I_Set, 0, 0, 0);
         else
            Expect_Word (W_Else);
            Instruction (I_Set, 0, 0, 1);
            Jump (Behind);
            Put_Label (Second);
            Binary (2);
            Expect_Type (T_Boolean);
         end if;
         Put_Label (Behind);
      end loop;
   end Expression;

   --  ------ Statements

   procedure Statement;

   procedure Statements is     --  until end, else, elsif or when
   begin
      while not Is_Word (W_End) and then not Is_Word (W_Else) and then not Is_Word (W_Elsif) and then not Is_Word (W_When) loop
         Statement;
      end loop;
   end Statements;

   procedure Condition (Label : Integer) is
   begin
      Expression;
      Expect_Type (T_Boolean);
      Jump_If_False (Label);
   end Condition;

   procedure If_Statement is
      Behind : constant Integer := New_Label;
      Other  : Integer := 0;
   begin
      loop
         Next;     --  if or elsif
         Other := New_Label;
         Condition (Other);
         Expect_Word (W_Then);
         Statements;
         Jump (Behind);
         Put_Label (Other);
         exit when not Is_Word (W_Elsif);
      end loop;
      if Is_Word (W_Else) then
         Next;
         Statements;
      end if;
      Put_Label (Behind);
      Expect_Word (W_End);
      Expect_Word (W_If);
   end If_Statement;

   function New_Place return Integer is     --  8 bytes in the frame
   begin
      Frame := Frame + 8;
      return -Frame;
   end New_Place;

   procedure Case_Statement is
      Behind : constant Integer := New_Label;
      Place  : constant Integer := New_Place;
      Other  : Integer := 0;
      Within : Integer := 0;
      More   : Integer := 0;
      T      : Integer := 0;
      Whole  : Boolean := False;
   begin
      Next;
      Expression;
      To_Value;
      T := X_Type;
      if not Is_Scalar (T) then
         Fail ("number or character expected");
      end if;
      Instruction (I_Store64, 0, 7, Place);
      Expect_Word (W_Is);
      while Is_Word (W_When) loop
         Other := New_Label;
         Next;
         if Whole then
            Fail ("others is the last case");
         end if;
         if Is_Word (W_Others) then
            Next;
            Whole := True;
         else
            Within := New_Label;
            loop
               if (Kind = A_Letter) /= (T = T_Character) then
                  Fail ("wrong type");
               end if;
               Instruction (I_Load64, 0, 7, Place);
               Instruction (I_Set, 1, 0, Constant_Value);
               Instruction (I_Equal, 0, 1, 0);
               exit when not Is_Char ('|');
               Next;
               More := New_Label;
               Jump_If_False (More);
               Jump (Within);
               Put_Label (More);
            end loop;
            Jump_If_False (Other);
            Put_Label (Within);
         end if;
         Expect_Two ('=', '>');
         Statements;
         Jump (Behind);
         Put_Label (Other);
      end loop;
      if not Whole then
         Fail ("others is missing");
      end if;
      Put_Label (Behind);
      Expect_Word (W_End);
      Expect_Word (W_Case);
   end Case_Statement;

   procedure End_Loop (Top : Integer; Behind : Integer) is
   begin
      Expect_Word (W_End);
      Expect_Word (W_Loop);
      Jump (Top);
      Put_Label (Behind);
   end End_Loop;

   procedure For_Statement is     --  the variable and the last value stand in the frame
      Before  : constant Integer := Symbols;
      Top     : constant Integer := New_Label;
      Counter : constant Integer := New_Place;
      Bound   : constant Integer := New_Place;
      Name    : Integer := 0;
      Step    : Integer := 1;
      T       : Integer := 0;
   begin
      Next;
      Name := New_Name;
      Expect_Word (W_In);
      if Is_Word (W_Reverse) then
         Next;
         Step := -1;
      end if;
      if Kind = A_Name and then Source (At_Place) = ''' and then Lower (Source (At_Place + 1)) = 'r' then     --  array'Range
         T := Name_Symbol (New_Name);
         Named (T);
         Next;
         Next;
         T := X_Type;
         if T_Kind (T) = T_Open then
            Instruction (I_Load64, 0, X_Base, X_Distance);
         else
            Instruction (I_Set, 0, 0, T_Low (T) + T_Count (T) - 1);
         end if;
         Instruction (I_Store64, 0, 7, Bound);
         Instruction (I_Set, 0, 0, T_Low (T));
         Instruction (I_Store64, 0, 7, Counter);
      else
         Binary (3);
         Expect_Type (T_Integer);
         if Step > 0 then
            Instruction (I_Store64, 0, 7, Counter);
         else
            Instruction (I_Store64, 0, 7, Bound);
         end if;
         Expect_Two ('.', '.');
         Binary (3);
         Expect_Type (T_Integer);
         if Step > 0 then
            Instruction (I_Store64, 0, 7, Bound);
         else
            Instruction (I_Store64, 0, 7, Counter);
         end if;
      end if;
      New_Symbol (Name, Local_Variable, T_Integer);
      S_Place (Symbols) := Counter;
      S_Fixed (Symbols) := 1;
      Expect_Word (W_Loop);
      Put_Label (Top);
      Instruction (I_Load64, 0, 7, Counter);
      Instruction (I_Load64, 1, 7, Bound);
      if Step > 0 then
         Instruction (I_Less_Equal, 0, 1, 0);
      else
         Instruction (I_Greater_Equal, 0, 1, 0);
      end if;
      Jump_If_False (Exit_Label);
      Statements;
      Instruction (I_Load64, 0, 7, Counter);
      Instruction (I_Add_Number, 0, 0, Step);
      Instruction (I_Store64, 0, 7, Counter);
      End_Loop (Top, Exit_Label);
      Leave_Scope (Before);
   end For_Statement;

   procedure Loop_Statement is
      Old_Exit : constant Integer := Exit_Label;
      Top      : Integer := 0;
   begin
      Exit_Label := New_Label;
      if Is_Word (W_For) then
         For_Statement;
      else
         Top := New_Label;
         Put_Label (Top);
         if Is_Word (W_While) then
            Next;
            Condition (Exit_Label);
         end if;
         Expect_Word (W_Loop);
         Statements;
         End_Loop (Top, Exit_Label);
      end if;
      Exit_Label := Old_Exit;
   end Loop_Statement;

   procedure Exit_Statement is
      Behind : constant Integer := New_Label;
   begin
      Next;
      if Exit_Label = 0 then
         Fail ("exit outside of a loop");
      end if;
      if Is_Word (W_When) then
         Next;
         Condition (Behind);
      end if;
      Jump (Exit_Label);
      Put_Label (Behind);
   end Exit_Statement;

   procedure Return_Statement is
   begin
      Next;
      if Result_Type /= No_Type then
         Expression;
         Expect_Type (Result_Type);
      end if;
      Jump (Return_Label);
   end Return_Statement;

   procedure Assignment is     --  or the call of a procedure
      T        : Integer := 0;
      Base     : Integer := 0;
      Distance : Integer := 0;
   begin
      Primary;
      if not Is_Two (':', '=') then
         if X_Place or else X_Type /= No_Type then
            Fail (":= expected");
         end if;
         return;
      end if;
      if not X_Place or else X_Fixed = 1 or else not Is_Scalar (X_Type) then
         Fail ("no variable with a single value on the left");
      end if;
      T := X_Type;
      Base := X_Base;
      Distance := X_Distance;
      if Base = 0 then
         Instruction (I_Push, 0, 0, 0);
      end if;
      Next;
      Expression;
      Expect_Type (T);
      if Base = 0 then
         Instruction (I_Pop, 1, 0, 0);
         Base := 1;
      end if;
      Store (T, Base, Distance);
   end Assignment;

   procedure Statement is
      Word : Integer := 0;
   begin
      if Kind = A_Name then
         Word := Value;
      end if;
      case Word is
         when W_If => If_Statement;
         when W_Case => Case_Statement;
         when W_Loop | W_While | W_For => Loop_Statement;
         when W_Exit => Exit_Statement;
         when W_Return => Return_Statement;
         when W_Null => Next;
         when others => Assignment;
      end case;
      Expect (';');
   end Statement;

   --  ------ Program

   procedure Write_Checks is
   begin
      for I in 1 .. Checks loop
         Put_Label (Check_Label (I));
         Instruction (I_Set, 3, 0, Check_Line (I));
         Flush;
         Out_Line ("call x_outside");
      end loop;
      Checks := 0;
   end Write_Checks;

   procedure Write_Texts is
      Byte : Integer := 0;
   begin
      for I in Texts_Written + 1 .. Texts loop
         Out_Text (":d");
         Out_Hex (I);
         Put_Byte (10);
         for J in 0 .. Text_Size (I) - 1 loop
            Byte := Character'Pos (Text (Text_First (I) + J));
            Out_Digit (Byte / 16);
            Out_Digit (Byte mod 16);
            Put_Byte (32);
         end loop;
         Out_Line ("00");
      end loop;
      Texts_Written := Texts;
   end Write_Texts;

   procedure Variables (Class : Integer) is     --  A, B : [constant] TYPE := value;
      First : constant Integer := Symbols + 1;
      T     : Integer := 0;
      Fixed : Integer := 0;
      Base  : Integer := 7;
   begin
      New_Symbol (New_Name, Class, 0);
      while Is_Char (',') loop
         Next;
         New_Symbol (New_Name, Class, 0);
      end loop;
      Expect (':');
      if Is_Word (W_Constant) then
         Next;
         Fixed := 1;
         if Is_Two (':', '=') then     --  a number with a name
            Next;
            S_Class (Symbols) := A_Constant;
            S_Type (Symbols) := T_Integer;
            S_Place (Symbols) := Constant_Value;
            Expect (';');
            return;
         end if;
      end if;
      T := Read_Type;
      if T_Kind (T) = T_Open then
         Fail ("an array of unknown length is only an argument");
      end if;
      for S in First .. Symbols loop
         S_Type (S) := T;
         S_Fixed (S) := Fixed;
         if Class = Global_Variable then
            Globals := Aligned (Globals, T);
            S_Place (S) := Globals;
            Globals := Globals + T_Size (T);
         else
            Frame := (Frame + T_Size (T) + 7) / 8 * 8;
            S_Place (S) := -Frame;
         end if;
      end loop;
      if Frame > 1000000 then
         Fail ("too many bytes of local variables");
      end if;
      if Is_Two (':', '=') then
         Next;
         if Symbols > First then
            Fail ("in this subset only one variable gets a first value");
         end if;
         if Class = Global_Variable then
            Base := 6;
         end if;
         Name_Symbol (S_Name (First)) := S_Before (First);     --  not yet known in its own value
         Expression;
         Expect_Type (T);
         Store (T, Base, S_Place (First));
         Name_Symbol (S_Name (First)) := First;
      end if;
      Expect (';');
   end Variables;

   procedure Arguments (S : Integer) is     --  (A : Integer; B : in out Numbers)
      First : constant Integer := Symbols + 1;
      Last  : Integer := S;
      Place : Integer := 16;
      Fixed : Integer := 1;
      T     : Integer := 0;
   begin
      if Is_Char ('(') then
         loop
            Next;
            New_Symbol (New_Name, Local_Variable, 0);
            Expect (':');
            Fixed := 1;
            if Is_Word (W_In) then
               Next;
               if Is_Word (W_Out) then
                  Next;
                  Fixed := 0;
               end if;
            end if;
            T := Read_Type;
            if T_Kind (T) = T_Record or else T_Kind (T) = T_Array or else (Fixed = 0 and then Is_Scalar (T)) then
               Fail ("in this subset arguments are single values and arrays of unknown length");
            end if;
            S_Type (Symbols) := T;
            S_Fixed (Symbols) := Fixed;
            S_Next (Last) := Symbols;
            Last := Symbols;
            Place := Place + (T_Size (T) + 7) / 8 * 8;
            exit when not Is_Char (';');
         end loop;
         Expect (')');
      end if;
      for A in First .. Symbols loop
         Place := Place - (T_Size (S_Type (A)) + 7) / 8 * 8;
         S_Place (A) := Place;     --  the last argument stands at t7 + 16
      end loop;
   end Arguments;

   procedure Start_Body (Name : Integer) is
   begin
      Put_Label (Return_Label);
      Out_Line ("stack_from t7");
      Out_Line ("pop t7");
      Out_Line ("return");
      Put_Byte (58);
      Out_Name (Name);
      Put_Byte (10);
      Out_Line ("push t7");
      Out_Line ("stack_to t7");
      Out_Text ("reserve ");
      Out_Hex (Frame);
      Put_Byte (10);
   end Start_Body;

   procedure Subprogram is
      Is_Function : constant Boolean := Is_Word (W_Function);
      Name        : Integer := 0;
      S           : Integer := 0;
      Count       : Integer := 0;
      Start       : constant Integer := New_Label;
   begin
      Next;
      Name := New_Name;
      S := Name_Symbol (Name);
      if S = 0 then
         New_Symbol (Name, A_Procedure, No_Type);
         S := Symbols;
      elsif S_Class (S) /= A_Procedure or else S_Place (S) = 1 then
         Fail ("declared twice");
      end if;
      Count := Symbols;
      Arguments (S);
      if Is_Function then
         Expect_Word (W_Return);
         S_Type (S) := Read_Type;
         if not Is_Scalar (S_Type (S)) then
            Fail ("in this subset a result is a single value");
         end if;
      end if;
      if Is_Char (';') then     --  the body follows later
         Next;
         Leave_Scope (Count);
         return;
      end if;
      S_Place (S) := 1;
      Result_Type := S_Type (S);
      Frame := 0;
      Return_Label := New_Label;
      Put_Label (Start);
      Expect_Word (W_Is);
      while not Is_Word (W_Begin) loop
         Variables (Local_Variable);
      end loop;
      Next;
      Statements;
      Expect_Word (W_End);
      if Value /= Name then
         Fail ("the name of the procedure is expected");
      end if;
      Next;
      Expect (';');
      if Is_Function then     --  a function that ends without a result
         Line_With_Label ("jump", New_Check);
      end if;
      Start_Body (Name);
      Jump (Start);
      Write_Checks;
      Write_Texts;
      Leave_Scope (Count);
   end Subprogram;

   procedure Enter_Words (S : String) is     --  in the order of the constants, a blank behind each
      First : Integer := Word_Place;
   begin
      for I in S'Range loop
         Source (Word_Place) := S (I);
         if S (I) = ' ' then
            First := Find_Name (First, Word_Place - First);
            First := Word_Place + 1;
         end if;
         Word_Place := Word_Place + 1;
      end loop;
   end Enter_Words;

   procedure Outside_Procedure (S : String; Has_Argument : Boolean; Result : Integer) is     --  of the host
      Place : constant Integer := Max_Source - 150 + 20 * Symbols;
   begin
      for I in S'Range loop
         Source (Place + I) := S (I);
      end loop;
      New_Symbol (Find_Name (Place + 1, S'Length), A_Procedure, Result);
      S_Place (Symbols) := 1;
      if Has_Argument then
         New_Symbol (0, Local_Variable, T_Integer);
         S_Fixed (Symbols) := 1;
         S_Next (Symbols - 1) := Symbols;
      end if;
   end Outside_Procedure;

   procedure Declarations is     --  the first values of the variables are part of the start, which goes from piece to piece
      Piece : Integer := 0;
   begin
      while not Is_Word (W_Begin) loop
         if Is_Word (W_Type) then
            Next;
            Type_Declaration;
         elsif Is_Word (W_Procedure) or else Is_Word (W_Function) then
            Piece := New_Label;
            Jump (Piece);
            Subprogram;
            Put_Label (Piece);
         else
            Variables (Global_Variable);
         end if;
      end loop;
   end Declarations;

   --  First values of variables, then the statements of the main procedure. Its frame is known only at the end
   procedure Program is
      Name  : Integer := 0;
      First : constant Integer := New_Label;
   begin
      while not Is_Word (W_Procedure) loop     --  with Host; use Host;
         if Kind = At_End then
            Fail ("procedure expected");
         end if;
         Next;
      end loop;
      Next;
      Name := New_Name;
      Expect_Word (W_Is);
      Out_Line ("jump memory");
      Put_Label (First);
      Declarations;
      Next;
      Frame := 0;
      Return_Label := New_Label;
      Result_Type := No_Type;
      Statements;
      Expect_Word (W_End);
      if Value /= Name then
         Fail ("the name of the program is expected");
      end if;
      Put_Label (Return_Label);
      Out_Line ("set t0 0");
      Out_Line ("push t0");
      Out_Line ("call f_stop");
      Out_Line (":memory");
      Out_Line ("copy t5 t0");
      Out_Text ("set t0 ");
      Out_Hex (Globals);
      Put_Byte (10);
      Out_Line ("load64 t1 t5 18");
      Out_Line ("call_address t1");
      Out_Line ("copy t6 t0");
      Out_Line ("store64 t5 t6 0");
      Out_Line ("stack_to t7");
      Out_Text ("reserve ");
      Out_Hex (Frame);
      Put_Byte (10);
      Jump (First);
      Write_Checks;
      Write_Texts;
   end Program;

begin
   C := Get_Byte;
   while C >= 0 loop
      Limit (Length, Max_Source - 600);
      Length := Length + 1;
      Source (Length) := Character'Val (C);
      C := Get_Byte;
   end loop;
   Source (Length + 1) := Character'Val (10);
   Enter_Words ("with use procedure function is begin end constant type array of record range in out return if then elsif else ");
   Enter_Words ("case when others loop while for reverse exit null and or not mod rem true false pos val length last first ");
   Enter_Words ("integer character boolean string positive ");
   New_Type (T_Integer, 0, 0, 0, 4);
   New_Type (T_Character, 0, 0, 0, 1);
   New_Type (T_Boolean, 0, 0, 0, 1);
   New_Type (T_Open, T_Character, 1, 0, 16);
   String_Type := Types;
   Outside_Procedure ("get_byte", False, T_Integer);
   Outside_Procedure ("put_byte", True, No_Type);
   Outside_Procedure ("put_error_byte", True, No_Type);
   Outside_Procedure ("stop", True, No_Type);
   Next;
   Program;
end Ada1;
