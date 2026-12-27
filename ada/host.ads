--  The four operations of A1 for a build with GNAT
package Host is
   function Get_Byte return Integer;
   procedure Put_Byte (B : Integer);
   procedure Put_Error_Byte (B : Integer);
   procedure Stop (Status : Integer);
end Host;
