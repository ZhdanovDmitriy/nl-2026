with Ada.Text_IO;
with Ada.Command_Line;
with Ada.Strings;
with Ada.Strings.Fixed;

procedure Main is
   use Ada.Text_IO;

   Max_Measurements : constant := 1000;
   Name_Size        : constant := 24;

   type Measurement is record
      Name     : String (1 .. Name_Size) := (others => ' ');
      Name_Len : Natural := 0;
      Value    : Float := 0.0;
   end record;

   type Measurement_Array is array (Positive range <>) of Measurement;

   protected type Journal is
      entry Start_Read;
      entry End_Read;
      entry Start_Write;
      entry End_Write;
      function Snapshot return Measurement_Array;
      procedure Append (M : Measurement);
      function Read_Count return Natural;
      function Write_Count return Natural;
   private
      Readers : Natural := 0;
      Writing : Boolean := False;
      Data    : Measurement_Array (1 .. Max_Measurements);
      Used    : Natural := 0;
      Reads   : Natural := 0;
      Writes  : Natural := 0;
   end Journal;

   protected body Journal is
      entry Start_Read when not Writing is
      begin
         Readers := Readers + 1;
      end Start_Read;

      entry End_Read when True is
      begin
         Readers := Readers - 1;
         Reads := Reads + 1;
      end End_Read;

      entry Start_Write when Readers = 0 and not Writing is
      begin
         Writing := True;
      end Start_Write;

      entry End_Write when True is
      begin
         Writing := False;
         Writes := Writes + 1;
      end End_Write;

      function Snapshot return Measurement_Array is
      begin
         return Result : Measurement_Array (1 .. Used) do
            Result := Data (1 .. Used);
         end return;
      end Snapshot;

      procedure Append (M : Measurement) is
      begin
         if Used < Max_Measurements then
            Used := Used + 1;
            Data (Used) := M;
         end if;
      end Append;

      function Read_Count return Natural is (Reads);
      function Write_Count return Natural is (Writes);
   end Journal;

   protected Logger is
      procedure Put (Text : String);
   end Logger;

   protected body Logger is
      procedure Put (Text : String) is
      begin
         Put_Line (Text);
      end Put;
   end Logger;

   function Img (N : Integer) return String is
      S : constant String := Integer'Image (N);
   begin
      return Ada.Strings.Fixed.Trim (S, Ada.Strings.Left);
   end Img;

   function Fixed3 (V : Float) return String is
      Negative : constant Boolean := V < 0.0;
      Scaled   : constant Integer := Integer (abs V * 1000.0 + 0.5);
      Whole    : constant Integer := Scaled / 1000;
      Frac     : constant Integer := Scaled mod 1000;
   begin
      return (if Negative then "-" else "") & Img (Whole) & "." &
        (if Frac < 100 then "0" else "") &
        (if Frac < 10 then "0" else "") &
        Img (Frac);
   end Fixed3;

   Journal_Data : Journal;

   Readers_Total : Positive := 1;
   Writers_Total : Positive := 1;
   Iterations    : Positive := 1;

   task type Reader_Task is
      entry Start (Id : Positive);
   end Reader_Task;

   task body Reader_Task is
      My_Id : Positive := 1;
   begin
      accept Start (Id : Positive) do
         My_Id := Id;
      end Start;

      for Iteration in 1 .. Iterations loop
         Journal_Data.Start_Read;
         declare
            Snap : Measurement_Array := Journal_Data.Snapshot;
            Sum  : Float := 0.0;
         begin
            for M of Snap loop
               Sum := Sum + M.Value;
            end loop;
            Journal_Data.End_Read;
            Logger.Put
              ("reader" & Img (My_Id) &
               ": count=" & Img (Snap'Length) &
               ", sum=" & Fixed3 (Sum));
         end;
         delay 0.002;
      end loop;
   end Reader_Task;

   task type Writer_Task is
      entry Start (Id : Positive);
   end Writer_Task;

   task body Writer_Task is
      M     : Measurement;
      My_Id : Positive := 1;
      Kind  : constant String := "writer";
   begin
      accept Start (Id : Positive) do
         My_Id := Id;
      end Start;

      for Iteration in 1 .. Iterations loop
         M.Name_Len := Kind'Length;
         M.Name (1 .. Kind'Length) := Kind;
         M.Value := 100.0 + Float (My_Id) + Float (Iteration) / 10.0;
         Journal_Data.Start_Write;
         Journal_Data.Append (M);
         Journal_Data.End_Write;
         Logger.Put
           ("writer" & Img (My_Id) & ": appended " & Fixed3 (M.Value));
         delay 0.003;
      end loop;
   end Writer_Task;

   procedure Read_Initial_File (Path : String; Count : out Natural; Sum : out Float) is
      File : File_Type;
      Count_Local : Natural := 0;
      Sum_Local   : Float := 0.0;
   begin
      Open (File, In_File, Path);
      while not End_Of_File (File) loop
         declare
            Line  : constant String := Get_Line (File);
            Space : Natural := 0;
         begin
            if Line'Length > 0 then
               for I in Line'Range loop
                  if Line (I) = ' ' then
                     Space := I;
                  end if;
               end loop;
               if Space > Line'First and then Space < Line'Last then
                  declare
                     M    : Measurement;
                     Left : constant String := Line (Line'First .. Space - 1);
                     Len  : constant Natural := Natural'Min (Left'Length, Name_Size);
                  begin
                     M.Name_Len := Len;
                     M.Name (1 .. Len) := Left (Left'First .. Left'First + Len - 1);
                     M.Value := Float'Value (Line (Space + 1 .. Line'Last));
                     Journal_Data.Append (M);
                     Count_Local := Count_Local + 1;
                     Sum_Local := Sum_Local + M.Value;
                  exception
                     when others =>
                        Put_Line ("warning: bad line: " & Line);
                  end;
               end if;
            end if;
         end;
      end loop;
      Close (File);
      Count := Count_Local;
      Sum := Sum_Local;
   exception
      when others =>
         Put_Line ("error: cannot read " & Path);
         raise;
   end Read_Initial_File;

   function Expected_Added_Sum (Writers : Natural; Iter : Natural) return Float is
      Sum : Float := 0.0;
   begin
      for W in 1 .. Writers loop
         for I in 1 .. Iter loop
            Sum := Sum + 100.0 + Float (W) + Float (I) / 10.0;
         end loop;
      end loop;
      return Sum;
   end Expected_Added_Sum;

   procedure Parse_Positive (Text : String; Name : String; Value : out Positive) is
   begin
      Value := Positive'Value (Text);
      if Value < 1 then
         raise Constraint_Error;
      end if;
   exception
      when others =>
         Put_Line ("error: " & Name & " must be a positive number");
         raise;
   end Parse_Positive;

begin
   if Ada.Command_Line.Argument_Count /= 4 then
      Put_Line ("usage: main <readers> <writers> <iterations> <measurements.txt>");
      Ada.Command_Line.Set_Exit_Status (2);
      return;
   end if;

   Parse_Positive (Ada.Command_Line.Argument (1), "readers", Readers_Total);
   Parse_Positive (Ada.Command_Line.Argument (2), "writers", Writers_Total);
   Parse_Positive (Ada.Command_Line.Argument (3), "iterations", Iterations);

   declare
      Initial_Count : Natural;
      Initial_Sum   : Float;
   begin
      Read_Initial_File (Ada.Command_Line.Argument (4), Initial_Count, Initial_Sum);

      Put_Line
        ("start: initial=" & Img (Initial_Count) &
         ", readers=" & Img (Readers_Total) &
         ", writers=" & Img (Writers_Total) &
         ", iterations=" & Img (Iterations));

      declare
         Readers : array (1 .. Readers_Total) of Reader_Task;
         Writers : array (1 .. Writers_Total) of Writer_Task;
      begin
         for I in Readers'Range loop
            Readers (I).Start (I);
         end loop;
         for I in Writers'Range loop
            Writers (I).Start (I);
         end loop;
      end;

      declare
         Final  : constant Measurement_Array := Journal_Data.Snapshot;
         Sum    : Float := 0.0;
         Min_V  : Float := Float'Last;
         Max_V  : Float := Float'First;
         Added  : constant Float := Expected_Added_Sum (Writers_Total, Iterations);
         Expect : constant Float := Initial_Sum + Added;
         Avg    : Float := 0.0;
         Ok     : Boolean;
      begin
         for M of Final loop
            Sum := Sum + M.Value;
            if M.Value < Min_V then
               Min_V := M.Value;
            end if;
            if M.Value > Max_V then
               Max_V := M.Value;
            end if;
         end loop;
         if Final'Length > 0 then
            Avg := Sum / Float (Final'Length);
         end if;

         Ok := Final'Length = Initial_Count + Writers_Total * Iterations
           and then abs (Sum - Expect) < 0.01;

         Put_Line ("");
         Put_Line ("readings: count=" & Img (Final'Length));
         Put_Line ("sum:      " & Fixed3 (Sum));
         Put_Line ("avg:      " & Fixed3 (Avg));
         if Final'Length > 0 then
            Put_Line ("min:      " & Fixed3 (Min_V));
            Put_Line ("max:      " & Fixed3 (Max_V));
         end if;
         Put_Line ("reads:    " & Img (Journal_Data.Read_Count));
         Put_Line ("writes:   " & Img (Journal_Data.Write_Count));
         Put_Line
           ("expected: count=" & Img (Initial_Count + Writers_Total * Iterations) &
            ", sum=" & Fixed3 (Expect));
         Put_Line ("invariants: " & (if Ok then "ok" else "FAIL"));
         if not Ok then
            Ada.Command_Line.Set_Exit_Status (1);
         end if;
      end;
   end;
end Main;
