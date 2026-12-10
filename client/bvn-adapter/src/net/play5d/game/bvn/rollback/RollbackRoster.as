package net.play5d.game.bvn.rollback
{
   import flash.filesystem.*;
   import net.play5d.game.bvn.data.FighterVO;
   public final class RollbackRoster
   {
      private static var data:Object;
      private static var language:Object;
      public static function label(id:String,assist:Boolean=false,mapLabel:Boolean=false) : String
      {
         try{if(!language){var s:FileStream=new FileStream();s.open(File.applicationDirectory.resolvePath("lang/zh-CN.json"),"read");language=JSON.parse(s.readUTFBytes(s.bytesAvailable));s.close();}
            var names:Object=language.name,table:Object=mapLabel?names.map:assist?names.assist:names.fighter,row:Object=table[id];return row is String?String(row):(row && row.name?String(row.name):id);
         }catch(e:Error){return id;}
      }
      public static function get catalog() : Object
      {if(!data){var s:FileStream=new FileStream();s.open(new File(File.applicationDirectory.nativePath).parent.resolvePath("build/rollback-assets/roster.json"),"read");data=JSON.parse(s.readUTFBytes(s.bytesAvailable));s.close();}return data;}
      public static function find(id:String,assist:Boolean=false) : Object
      {for each(var row:Object in (assist?catalog.assists:catalog.fighters))if(row.id==id && row.selectable!==false)return row;throw new Error("Unknown or unavailable roster ID: "+id);}
      public static function map(id:String) : Object
      {for each(var row:Object in catalog.maps)if(row.id==id)return row;throw new Error("Unknown map ID: "+id);}
      public static function fighter(id:String,assist:Boolean=false) : FighterVO
      {var row:Object=find(id,assist),f:FighterVO=new FighterVO();f.id=id;f.name=f.nameCn=label(id,assist);f.startFrame=row.startFrame;f.comicType=row.comicType;f.level=row.level;
         f.fileUrl="fighter/"+row.resource+".swf";f.hurtless=row.hurtless || 0;return f;}
      public static function resource(id:String,assist:Boolean=false) : String {return find(id,assist).resource;}
   }
}
