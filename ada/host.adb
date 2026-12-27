with Interfaces.C; use Interfaces.C;
with GNAT.OS_Lib;
package body Host is
   function getchar return int with Import, Convention => C;
   function putchar (B : int) return int with Import, Convention => C;
   function fflush (File : size_t) return int with Import, Convention => C;
   function write (File : int; S : char_array; N : size_t) return long with Import, Convention => C;

   function Get_Byte return Integer is (Integer (getchar));

   procedure Put_Byte (B : Integer) is
      Ignored : constant int := putchar (int (B));
   begin
      null;
   end Put_Byte;

   procedure Put_Error_Byte (B : Integer) is
      Ignored : constant long := write (2, [char'Val (B)], 1);
   begin
      null;
   end Put_Error_Byte;

   procedure Stop (Status : Integer) is
      Ignored : constant int := fflush (0);
   begin
      GNAT.OS_Lib.OS_Exit (Status);
   end Stop;
end Host;
