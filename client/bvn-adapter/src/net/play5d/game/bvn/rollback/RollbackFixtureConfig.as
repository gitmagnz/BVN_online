package net.play5d.game.bvn.rollback
{
   import flash.filesystem.File;
   import flash.filesystem.FileStream;
   import net.play5d.game.bvn.data.FighterVO;
   public final class RollbackFixtureConfig
   {
      public static function byakuya(id:String="byakuya") : FighterVO
      {
         if(id!="byakuya" && id!="byakuya_bankai")throw new Error("Unaudited fighter definition");
         var file:File=new File(File.applicationDirectory.nativePath).parent.resolvePath("config/fighter.xml");
         var stream:FileStream=new FileStream();stream.open(file,"read");var xml:XML=new XML(stream.readUTFBytes(stream.bytesAvailable));stream.close();
         var list:XMLList=xml..*.(attribute("id")==id);
         if(list.length()!=1)throw new Error("Fixed fighter definition missing or ambiguous");
         var row:XML=list[0],data:FighterVO=new FighterVO();
         data.id=String(row.@id);data.comicType=int(row.@comic_type);data.fileUrl=String(row.file.@url);data.startFrame=int(row.file.@startFrame);
         data.hurtless=int(row.@hurtless);data.level=int(row.@level);data.name=data.nameCn="Byakuya";
         if(data.startFrame!=(id=="byakuya"?1:2))throw new Error("Unexpected Byakuya form definition");
         return data;
      }
      public static function assist(id:String="kon") : FighterVO
      {
         var stream:FileStream=new FileStream();stream.open(new File(File.applicationDirectory.nativePath).parent.resolvePath("config/assist.xml"),"read");
         var xml:XML=new XML(stream.readUTFBytes(stream.bytesAvailable));stream.close();var list:XMLList=xml..*.(attribute("id")==id);
         if(list.length()!=1)throw new Error("Missing assist configuration");var row:XML=list[0],data:FighterVO=new FighterVO();
         data.id=id;data.comicType=int(row.@comic_type);data.fileUrl=String(row.file.@url);data.hurtless=int(row.@hurtless);data.name=data.nameCn=id;return data;
      }
   }
}
