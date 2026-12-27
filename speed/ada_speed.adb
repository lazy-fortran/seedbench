--  The five programs of core.f90 in Ada
with Ada.Text_IO; use Ada.Text_IO;
with Interfaces;  use Interfaces;

procedure Ada_Speed is

   subtype Int is Integer_32;
   subtype Long is Integer_64;
   subtype Word is Unsigned_64;
   type Ints is array (Positive range <>) of Int;
   type Words_64 is array (Positive range <>) of Word;
   type Bytes is array (Positive range <>) of Unsigned_8;
   type Ints_Access is access Ints;
   type Bytes_Access is access Bytes;

   function Image (N : Integer) return String is
      S : constant String := N'Image;
   begin
      return S (S'First + 1 .. S'Last);
   end Image;

   function Primes (Sieve : in out Ints) return Integer is
      Count : Integer := 0;
      J     : Integer;
   begin
      for I in Sieve'Range loop
         Sieve (I) := 1;
      end loop;
      for I in 2 .. Sieve'Last loop
         if Sieve (I) = 1 then
            Count := Count + 1;
            J := I + I;
            while J <= Sieve'Last loop
               Sieve (J) := 0;
               J := J + I;
            end loop;
         end if;
      end loop;
      return Count;
   end Primes;

   procedure Sink (A : in out Ints; First, Last : Integer) is
      Parent : Integer := First;
      Child  : Integer;
      Value  : constant Int := A (Parent);
   begin
      loop
         Child := 2 * Parent;
         exit when Child > Last;
         if Child < Last and then A (Child + 1) > A (Child) then
            Child := Child + 1;
         end if;
         exit when A (Child) <= Value;
         A (Parent) := A (Child);
         Parent := Child;
      end loop;
      A (Parent) := Value;
   end Sink;

   function Sort (A : in out Ints) return Integer is
      Random : Long := 1;
      Value  : Int;
      Check  : Int := 0;
   begin
      for X of A loop
         Random := Random * 48271 rem 2147483647;
         X := Int (Random);
      end loop;
      for I in reverse 1 .. A'Last / 2 loop
         Sink (A, I, A'Last);
      end loop;
      for I in reverse 2 .. A'Last loop
         Value := A (1);
         A (1) := A (I);
         A (I) := Value;
         Sink (A, 1, I - 1);
      end loop;
      for X of A loop
         Check := (Check * 31 + X rem 1000) rem 1000003;
      end loop;
      return Integer (Check);
   end Sort;

   function Matrix (N : Integer; A, B, C : in out Ints) return Integer is
      Sum   : Int;
      Check : Int := 0;
   begin
      for I in 1 .. N * N loop
         A (I) := Int (I rem 10);
         B (I) := Int (I rem 7);
      end loop;
      for I in 0 .. N - 1 loop
         for J in 0 .. N - 1 loop
            Sum := 0;
            for K in 0 .. N - 1 loop
               Sum := Sum + A (I * N + K + 1) * B (K * N + J + 1);
            end loop;
            C (I * N + J + 1) := Sum;
         end loop;
      end loop;
      for I in 1 .. N * N loop
         Check := (Check * 31 + C (I)) rem 1000003;
      end loop;
      return Integer (Check);
   end Matrix;

   Low : constant Word := 4294967295;

   function Rotate (X : Word; N : Natural) return Word is
     (Shift_Right (X, N) or (Shift_Left (X, 32 - N) and Low));

   procedure Multiply (A, B : Words_64; C : out Words_64) is
      Carry : Word;
   begin
      C := (others => 0);
      for I in A'Range loop
         Carry := 0;
         for J in B'Range loop
            Carry := Carry + C (I + J - 1) + A (I) * B (J);
            C (I + J - 1) := Carry and 65535;
            Carry := Shift_Right (Carry, 16);
         end loop;
         C (I + B'Last) := Carry;
      end loop;
   end Multiply;

   function Root (Prime : Word; Power : Integer) return Word is
      Whole    : Word := 1;
      Fraction : Word := 0;
      Digit    : Word;
      X        : Words_64 (1 .. 3);
      Y        : Words_64 (1 .. 6);
      Z        : Words_64 (1 .. 9);
   begin
      while (Whole + 1)**Power <= Prime loop
         Whole := Whole + 1;
      end loop;
      for Bit in reverse 0 .. 31 loop
         Digit := Shift_Left (1, Bit);
         Fraction := Fraction + Digit;
         X := (Fraction and 65535, Shift_Right (Fraction, 16), Whole);
         Multiply (X, X, Y);
         if Power = 2 then
            if Y (5) + 65536 * Y (6) >= Prime then
               Fraction := Fraction - Digit;
            end if;
         else
            Multiply (Y, X, Z);
            if Z (7) + 65536 * Z (8) >= Prime then
               Fraction := Fraction - Digit;
            end if;
         end if;
      end loop;
      return Fraction;
   end Root;

   procedure Constants (K, H : out Words_64) is
      Known    : Words_64 (1 .. 64);
      Found    : Integer := 0;
      Prime    : Word := 1;
      Is_Prime : Boolean;
   begin
      while Found < K'Last loop
         Prime := Prime + 1;
         Is_Prime := True;
         for I in 1 .. Found loop
            if Prime rem Known (I) = 0 then
               Is_Prime := False;
            end if;
         end loop;
         if Is_Prime then
            Found := Found + 1;
            Known (Found) := Prime;
            K (Found) := Root (Prime, 3);
            if Found <= H'Last then
               H (Found) := Root (Prime, 2);
            end if;
         end if;
      end loop;
   end Constants;

   procedure Sha256 (Text : in out Bytes; Length : Integer) is
      K, W     : Words_64 (1 .. 64);
      H, S     : Words_64 (1 .. 8);
      One, Two : Word;
      Bits     : Word := Word (Length) * 8;
      Total    : constant Integer := (Length + 72) / 64 * 64;
      Block    : Integer := 0;
      Digit    : constant String := "0123456789abcdef";
   begin
      Constants (K, H);
      Text (Length + 1) := 128;
      for I in Length + 2 .. Total loop
         Text (I) := 0;
      end loop;
      for I in 0 .. 7 loop
         Text (Total - I) := Unsigned_8 (Bits and 255);
         Bits := Shift_Right (Bits, 8);
      end loop;
      while Block < Total loop
         for I in 1 .. 16 loop
            W (I) := Shift_Left (Word (Text (Block + 4 * I - 3)), 24)
              or Shift_Left (Word (Text (Block + 4 * I - 2)), 16)
              or Shift_Left (Word (Text (Block + 4 * I - 1)), 8)
              or Word (Text (Block + 4 * I));
         end loop;
         for I in 17 .. 64 loop
            One := Rotate (W (I - 15), 7) xor Rotate (W (I - 15), 18) xor Shift_Right (W (I - 15), 3);
            Two := Rotate (W (I - 2), 17) xor Rotate (W (I - 2), 19) xor Shift_Right (W (I - 2), 10);
            W (I) := (W (I - 16) + One + W (I - 7) + Two) and Low;
         end loop;
         S := H;
         for I in 1 .. 64 loop
            One := Rotate (S (5), 6) xor Rotate (S (5), 11) xor Rotate (S (5), 25);
            One := One + S (8) + K (I) + W (I) + ((S (5) and S (6)) xor ((Low - S (5)) and S (7)));
            Two := Rotate (S (1), 2) xor Rotate (S (1), 13) xor Rotate (S (1), 22);
            Two := Two + ((S (1) and S (2)) xor (S (1) and S (3)) xor (S (2) and S (3)));
            S (8) := S (7);
            S (7) := S (6);
            S (6) := S (5);
            S (5) := (S (4) + One) and Low;
            S (4) := S (3);
            S (3) := S (2);
            S (2) := S (1);
            S (1) := (One + Two) and Low;
         end loop;
         for I in H'Range loop
            H (I) := (H (I) + S (I)) and Low;
         end loop;
         Block := Block + 64;
      end loop;
      for X of H loop
         for I in reverse 0 .. 7 loop
            Put (Digit (Integer (Shift_Right (X, 4 * I) and 15) + 1));
         end loop;
      end loop;
   end Sha256;

   procedure Make_Text (Text : out Bytes) is
      Random : Long := 1;
      Left   : Long := 3;
   begin
      for X of Text loop
         Random := Random * 48271 rem 2147483647;
         if Left = 0 then
            X := 32;
            Left := 2 + Random rem 4;
         else
            X := Unsigned_8 (97 + Random / 16 rem 12);
            Left := Left - 1;
         end if;
      end loop;
   end Make_Text;

   function Same (Text : Bytes; A, B, N : Integer) return Boolean is
   begin
      for I in 0 .. N - 1 loop
         if Text (A + I) /= Text (B + I) then
            return False;
         end if;
      end loop;
      return True;
   end Same;

   procedure Words (Text : in out Bytes; Head, Next, First, Length : in out Ints) is
      Different, Longest, Chain, Name, Start, Hash : Integer := 0;
      I : Integer := 1;
   begin
      Make_Text (Text);
      for X of Head loop
         X := 0;
      end loop;
      while I <= Text'Last loop
         Start := I;
         Hash := 0;
         while I <= Text'Last and then Text (I) /= 32 loop
            Hash := (Hash * 31 + Integer (Text (I))) rem 65536;
            I := I + 1;
         end loop;
         Name := Integer (Head (Hash + 1));
         Chain := 0;
         while Name /= 0 loop
            Chain := Chain + 1;
            exit when Integer (Length (Name)) = I - Start
              and then Same (Text, Integer (First (Name)), Start, I - Start);
            Name := Integer (Next (Name));
         end loop;
         if Name = 0 then
            Different := Different + 1;
            First (Different) := Int (Start);
            Length (Different) := Int (I - Start);
            Next (Different) := Head (Hash + 1);
            Head (Hash + 1) := Int (Different);
         end if;
         Longest := Integer'Max (Longest, Chain);
         I := I + 1;
      end loop;
      Put (Image (Different) & " " & Image (Longest));
   end Words;

   Choice     : Character;
   Result     : Integer := 0;
   A, B, C, D : Ints_Access;
   Text       : Bytes_Access;
begin
   Get (Choice);
   case Choice is
      when '1' =>
         A := new Ints (1 .. 5000000);
         for I in 1 .. 5 loop
            Result := Primes (A.all);
         end loop;
         Put (Image (Result));
      when '2' =>
         A := new Ints (1 .. 1000000);
         Put (Image (Sort (A.all)));
      when '3' =>
         A := new Ints (1 .. 360000);
         B := new Ints (1 .. 360000);
         C := new Ints (1 .. 360000);
         for I in 1 .. 2 loop
            Result := Matrix (600, A.all, B.all, C.all);
         end loop;
         Put (Image (Result));
      when '4' =>
         Text := new Bytes (1 .. 20000100);
         for I in Text'Range loop
            Text (I) := Unsigned_8 (I rem 128);
         end loop;
         Sha256 (Text.all, 20000000);
      when others =>
         Text := new Bytes (1 .. 20000000);
         A := new Ints (1 .. 65536);
         B := new Ints (1 .. 3000000);
         C := new Ints (1 .. 3000000);
         D := new Ints (1 .. 3000000);
         Words (Text.all, A.all, B.all, C.all, D.all);
   end case;
   New_Line;
end Ada_Speed;
