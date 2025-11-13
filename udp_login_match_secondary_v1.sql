USE [msdb]
GO

/****** Object:  StoredProcedure [dbo].[udp_login_match_secondary_v1]    Script Date: 13/11/2025 08:44:02 ******/
SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
CREATE proc [dbo].[udp_login_match_secondary_v1] @AllReplicas varchar(2000),@MailProfile varchar(500),@EMAILIDS varchar(2000),@changeDays int,@JobName varchar(200),@ExcludeLogins varchar(4000)
as
begin
SET NOCOUNT ON;

-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
EXEC msdb.dbo.sp_update_job
    @job_name = @JobName, 
    @enabled = 0;

DECLARE @StartIndex INT = 1;
    DECLARE @EndIndex INT;
    DECLARE @CurrentReplica NVARCHAR(100);

    -- Loop until we reach the end of the string
    WHILE @StartIndex > 0
    BEGIN
        -- Find the position of the next comma
        SET @EndIndex = CHARINDEX(',', @AllReplicas, @StartIndex);
        
        -- If a comma is found, extract the substring before it
        IF @EndIndex > 0
        BEGIN
            SET @CurrentReplica = SUBSTRING(@AllReplicas, @StartIndex, @EndIndex - @StartIndex);
            SET @StartIndex = @EndIndex + 1;  -- Move start index past the comma
        END
        ELSE
        BEGIN
            -- If no comma is found, this is the last replica, so extract the rest of the string
            SET @CurrentReplica = SUBSTRING(@AllReplicas, @StartIndex, LEN(@AllReplicas) - @StartIndex + 1);
            SET @StartIndex = 0;  -- End the loop
        END
        
     

	
if(SELECT top 1 COUNT(*) FROM master.sys.availability_groups AS AG LEFT OUTER JOIN master.sys.dm_hadr_availability_group_states AS HAGS ON AG.group_id = HAGS.group_id where AG.is_distributed=0 and HAGS.primary_replica=@CurrentReplica)>0
        begin 
		--Print 'Primary replica is '+@CurrentReplica;
		set @StartIndex=0;
		end
        
    END


/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

if (@changeDays =0) OR(@changeDays is null)
set @changeDays=1;
Declare  @serverstring nvarchar(max) = '',@sl nvarchar(max),@sl1 nvarchar(max),@sl2 nvarchar(max),@DiffLoginName nvarchar(200)='',@countForDiffNamelogin int=0,@DiffSID varbinary(100)
,@sr nvarchar(max),@sp nvarchar(max),@Error_Message varchar(4000)=''

set @serverstring='Server='+@CurrentReplica+';Trusted_Connection=yes;'
if object_id('tempdb..#login') is not null
Begin
drop table #login
end
If OBJECT_ID('HADRSyncLoginStatus') is null
Begin

Create table [dbo].[HADRSyncLoginStatus](
[ID] int Identity,
[Timestamp] date default convert(date,getdate()),
[LoginName] varchar(1000),
[CreateLogin] varchar(1000),
[DropLogin] varchar(1000),
[AlterLogin] varchar(1000),
[GrantPermission] varchar(1000),
[RevokePermission] varchar(1000),
[GrantServerRole] varchar(1000),
[RevokeServerRole] varchar(1000),
[IsErrorReported] bit default 0
)
end
create table #login (id  bigint identity(1,1),name nvarchar(2000),is_expiration_checked bit,is_policy_checked bit,LoginType Char(10),SID varbinary(100))
if object_id('tempdb..#login2') is not null
Begin
drop table #login2
end
create table #login2 (id  bigint identity(1,1),name nvarchar(2000),is_expiration_checked bit,is_policy_checked bit,LoginType Char(100),SID varbinary(100))
Select @sl = 'SELECT a.name,a.is_expiration_checked,a.is_policy_checked,SID
FROM OPENROWSET(''SQLNCLI'','''+@serverstring+''''+','''+'select sp.name,COALESCE(l.is_expiration_checked,0)as is_expiration_checked,COALESCE(l.is_policy_checked,0)as is_policy_checked,sp.type,sp.SID from sys.server_principals sp left join sys.sql_logins l on sp.name = l.name where sp.modify_date > getdate()-'+convert(varchar,@changeDays)+''''+') as a'
Select @sl2 = 'SELECT a.name,a.is_expiration_checked,a.is_policy_checked,a.type,SID
FROM OPENROWSET(''SQLNCLI'','''+@serverstring+''''+','''+'select sp.name,COALESCE(l.is_expiration_checked,0)as is_expiration_checked,COALESCE(l.is_policy_checked,0)as is_policy_checked,sp.type,sp.SID from sys.server_principals sp left join sys.sql_logins l on sp.name = l.name and sp.type in (''''U'''',''''S'''') where sp.name not like '''''+@CurrentReplica+'\%'''' '+''') as a'

Create Table #ErrorHandling(ID int identity,ErrorMessage varchar(4000),Reason varchar(100));

insert into #login (name,is_expiration_checked,is_policy_checked,SID)
exec sp_executesql @sl 

insert into #login2 (name,is_expiration_checked,is_policy_checked,LoginType,SID)
exec sp_executesql @sl2 

delete from #login where upper(name) like('NT SERVICE%');
delete from #login2 where upper(name) like('NT SERVICE%');

If(select COUNT(*) from #login2 l2  Left join sys.syslogins sp on l2.name=sp.name where sp.name is null and l2.LoginType in ('U','S') and l2.name not like'NT Service%')is not null
begin

MERGE #login AS Target
USING (select l2.name,is_expiration_checked,is_policy_checked,l2.[SID] from #login2 l2  Left join sys.syslogins sp on l2.name=sp.name where sp.name is null and l2.LoginType in ('U','S') and l2.name not like'NT Service%')	AS Source
ON Source.name = Target.name
WHEN NOT MATCHED BY Target THEN
    INSERT (name,is_expiration_checked,is_policy_checked,SID) 
    VALUES (Source.name,Source.is_expiration_checked, Source.is_policy_checked,Source.SID);
end
delete from #login where name in('sa',suser_name());

-------------------------------------------------Block to Exclude Logins-------------------------------------------------------------------------------------------------------------

DECLARE @StartIndexExLogin INT = 1;
    DECLARE @EndIndexExLogin INT;
    DECLARE @CurrentLogin NVARCHAR(100);

    -- Loop until we reach the end of the string
    WHILE @StartIndexExLogin > 0
    BEGIN
        -- Find the position of the next comma
        SET @EndIndexExLogin = CHARINDEX(',', @ExcludeLogins, @StartIndexExLogin);
        
        -- If a comma is found, extract the substring before it
        IF @EndIndexExLogin > 0
        BEGIN
            SET @CurrentLogin = SUBSTRING(@ExcludeLogins, @StartIndexExLogin, @EndIndexExLogin - @StartIndexExLogin);
			--print 'Current Login = '+@CurrentLogin
			delete from #login where name=@CurrentLogin
			delete from #login2 where name=@CurrentLogin
            SET @StartIndexExLogin = @EndIndexExLogin + 1;  -- Move start index past the comma
        END
        ELSE
        BEGIN
            -- If no comma is found, this is the last replica, so extract the rest of the string
            SET @CurrentLogin = SUBSTRING(@ExcludeLogins, @StartIndexExLogin, LEN(@ExcludeLogins) - @StartIndexExLogin + 1);
			--print 'Current Login = '+@CurrentLogin
			delete from #login where name=@CurrentLogin
			delete from #login2 where name=@CurrentLogin
            SET @StartIndexExLogin = 0;  -- End the loop
        END
END

-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
Declare @max bigint, @min bigint, @nm nvarchar(2000),@drop nvarchar(2000) 
,@create nvarchar(2000), @cmd nvarchar(2000)
Select @max = max(id), @min = min(id) from #login
while @min<=@max
begin


select @nm = name,@DiffSID=SID from #login where id = @min
set @DiffLoginName=@nm
set @countForDiffNamelogin=0;

--select * from #login

--select * from #login2

IF OBJECT_ID('tempdb..#tl') is not null
begin
Drop table #tl
end
Create table #tl (
DropScript	nvarchar(max),
CreateScript	nvarchar(max),
SrvPrincipal	nvarchar(max))


Select @sl1 = 'SELECT *
FROM OPENROWSET(''SQLNCLI'','''+@serverstring+''''+','''+'select DropScript,CreateScript,SrvPrincipal from ['+db_name()+'].[dbo].[SrvPrincipals] where DropScript is not null'''+') as a '

insert into #tl
exec sp_executesql @sl1 
delete from #tl where  SrvPrincipal <> @nm

SELECT  @drop= DropScript,@create=CreateScript FROM #tl
--select * from #tl
DECLARE @startDefaultDB INT = CHARINDEX('DEFAULT_DATABASE = [', @create) + LEN('DEFAULT_DATABASE = [');
-- Find the position of the closing bracket ']' after DEFAULT_DATABASE
DECLARE @endDefaultDB INT = CHARINDEX(']', @create, @startDefaultDB);

-- Extract the value
DECLARE @default_db NVARCHAR(128) = SUBSTRING(@create, @startDefaultDB, @endDefaultDB - @startDefaultDB);


if NOT exists(SELECT * from sys.databases where name=@default_db and state_desc in('RESTORING','ONLINE'))
begin
--- To change the default database 
	select * from #tl
Declare @start bigint,@end bigint,@len bigint
 select @start= charindex('DEFAULT_DATABASE',CreateScript) from #tl
Select @len=len(CreateScript) from #tl
Select @end= charindex(',',CreateScript,@start) from #tl

SELECT  @drop= DropScript,@create=LEFT(CreateScript,@start-1)+'DEFAULT_DATABASE = [master],'+RIGHT(CreateScript,@len-@end) FROM #tl
end

	 If Exists(select * from sys.server_principals where sid=@DiffSID and name<>@nm)
	 begin
	 set @countForDiffNamelogin=1;
	select @DiffLoginName=name from sys.server_principals where sid=@DiffSID and name<>@nm

	set @drop=replace(@drop,@nm,@DiffLoginName)
	set @create=replace(@create,@nm,@DiffLoginName)
	 end
	Declare @CheckSessionCount int=0;

select @CheckSessionCount=count(*) from sys.sysprocesses where loginame=@nm and loginame<>'sa'
If (@CheckSessionCount>0)
begin
	create table #SessionKill(id int identity,SPID int);
	insert into #SessionKill(SPID)  select spid from sys.sysprocesses where loginame=@nm
		Declare @killSessioncmd NVARCHAR(4000)='';
		while(@CheckSessionCount>0)
		begin
		select @killSessioncmd='KILL '+convert(nvarchar,SPID) from #SessionKill where id =@CheckSessionCount
		set @CheckSessionCount=@CheckSessionCount-1;
		EXEC sp_executesql @killSessioncmd
		end

	drop table #SessionKill
end
/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/

Begin try
exec sp_executesql @drop
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm)
update HADRSyncLoginStatus set [DropLogin] =@drop where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm
else
insert into HADRSyncLoginStatus([DropLogin],[LoginName])select @drop,@nm;
end try
BEGIN CATCH
SELECT @Error_Message=ERROR_MESSAGE() 
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message],'Error while dropping Login = ['+@nm+']'  as ErrorHandlingFromDROP
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm)
update HADRSyncLoginStatus set [IsErrorReported]=1, [DropLogin] =@Error_Message+ ' | Error while dropping Login = ['+@nm+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm
else
insert into HADRSyncLoginStatus([DropLogin],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while dropping Login = ['+@nm+']',@nm,1;
END CATCH

set @Error_Message=''

Begin try
exec sp_executesql @create
--print 'InLoginCREATETRY'
--CREATE LOGIN [Test7] WITH PASSWORD=N'Test1@1234', DEFAULT_DATABASE=[master], CHECK_EXPIRATION=OFF, CHECK_POLICY=OFF,SID=0x31E173FA0AE1D747B92253D42DF1E902
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm)
update HADRSyncLoginStatus set [CreateLogin] =@create where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm
else
insert into HADRSyncLoginStatus([CreateLogin],[LoginName])select @create,@nm;
end try
BEGIN CATCH
--print 'InLoginCREATECatch'
SELECT @Error_Message=ERROR_MESSAGE() 
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message], 'Error while creating login = ['+@nm+']'  as ErrorHandlingFromCREATELogin
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm)
update HADRSyncLoginStatus set [IsErrorReported]=1, [CreateLogin] =@Error_Message+ ' | Error while Creating Login = ['+@nm+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@nm
else
insert into HADRSyncLoginStatus([CreateLogin],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while Creating Login = ['+@nm+']',@nm,1;
END CATCH
set @Error_Message=''

/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
if not exists(select * from sys.server_principals where name=@DiffLoginName and type='U')
begin
--- Apply Password policy
set @cmd='';
			select @cmd='Alter login ['+@DiffLoginName+'] WITH CHECK_EXPIRATION='+ CASE WHEN is_expiration_checked = 1 THEN 'ON' ELSE 'OFF' END
			+ ', CHECK_POLICY=' + 
			CASE WHEN is_policy_checked = 1 THEN 'ON' ELSE 'OFF' END 
			 from #login where name = @nm --and LoginType<>'U'

Begin try
exec sp_executesql @cmd
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [AlterLogin] =@cmd where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([AlterLogin],[LoginName])select @cmd,@DiffLoginName;
end try
begin catch
SELECT @Error_Message=ERROR_MESSAGE() 
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message], 'Error while Altering login =['+@DiffLoginName+']' as ErrorHandlingFromAlterLogin
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [IsErrorReported]=1, [AlterLogin] =@Error_Message+ ' | Error while Altering Login = ['+@DiffLoginName+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([AlterLogin],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while Altering Login = ['+@DiffLoginName+']',@DiffLoginName,1;
end catch
end
set @Error_Message=''

------ Assign Server Roles to user

Declare @srmax bigint,@srmin bigint

if object_id('tempdb..#tr') is not null
begin
drop table #tr
end

Create table #tr
(
ID INT IDENTITY(1,1),
LoginPrincipalId BIGINT,
LoginName NVARCHAR(MAX),
RoleName NVARCHAR(MAX),
DropScript NVARCHAR(MAX),
AddScript NVARCHAR(MAX)
)

		 
if object_id('tempdb..#tr1') is not null
begin
drop table #tr1
end

Create table #tr1
(
LoginPrincipalId BIGINT,
LoginName NVARCHAR(MAX),
RoleName NVARCHAR(MAX),
DropScript NVARCHAR(MAX),
AddScript NVARCHAR(MAX)
)


/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
Select @sr = 'SELECT *
FROM OPENROWSET(''SQLNCLI'','''+@serverstring+''''+','''+'select * from ['+db_name()+'].[dbo].[SrvRoles] where DropScript is not null'''+') as a '


insert into #tr1 (LoginPrincipalId ,
LoginName ,
RoleName,
DropScript ,
AddScript)
exec sp_executesql @sr 

	 
	 delete from #tr1 where  LoginName <> @nm

	 insert into #tr (LoginName ,
	RoleName,
	DropScript ,
	AddScript) 

	select LoginName ,
	RoleName,
	DropScript ,
	AddScript from #tr1


	 select @srmax = max(ID),@srmin = min (ID) from #tr
	 While @srmin <= @srmax
	 begin

	 SELECT @drop= a.DropScript,@create=a.AddScript from #tr a where ID = @srmin

IF(@DiffLoginName<>'' and @countForDiffNamelogin<>0)
begin
  set @drop=replace(@drop,@nm,@DiffLoginName)
	set @create=replace(@create,@nm,@DiffLoginName)
end
	

Begin try
exec sp_executesql @drop
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [RevokeServerRole] =@drop where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([RevokeServerRole],[LoginName])select @drop,@DiffLoginName;
end try
BEGIN CATCH
--print 'InServerRoleDrop'
SELECT @Error_Message=ERROR_MESSAGE() 
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message],'Error while Dropping server role for login = ['+@DiffLoginName+']' as ErrorHandlingFromDROPServerRole

IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [IsErrorReported]=1, [RevokeServerRole] =@Error_Message+ ' | Error while Dropping server role for  Login = ['+@DiffLoginName+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([RevokeServerRole],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while Dropping server role for login = ['+@DiffLoginName+']',@DiffLoginName,1;
END CATCH

set @Error_Message=''


Begin try
exec sp_executesql @create

IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [GrantServerRole] =@create where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([GrantServerRole],[LoginName])select @create,@DiffLoginName;
end try
BEGIN CATCH
--print 'InServerRoleCREATE'
SELECT @Error_Message=ERROR_MESSAGE() 
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message], 'Error while Granting server role for login = ['+@DiffLoginName+']'  as ErrorHandlingFromCREATEServerRole

IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [IsErrorReported]=1, [GrantServerRole] =@Error_Message+ ' | Error while Granting server role for login = ['+@DiffLoginName+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([GrantServerRole],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while Granting server role for login = ['+@DiffLoginName+']',@DiffLoginName,1;
END CATCH
 Set @srmin = @srmin +1
end	 --- Internal loop end
set @Error_Message=''

------ Taking care of explicit permissins
/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/

Declare @spmax bigint,@spmin bigint

if object_id('tempdb..#tp') is not null
begin
drop table #tp
end

Create table #tp
(
ID INT IDENTITY(1,1),
GranteePrincipalId bigint,
GranteeName nvarchar(max),
GrantorName nvarchar(max),
class_desc nvarchar(max),
permission_name nvarchar(max),
state_desc nvarchar(max),
RevokeScript nvarchar(max),
GrantScript nvarchar(max)
)


if object_id('tempdb..#tp1') is not null
begin
drop table #tp1
end

Create table #tp1
(

GranteePrincipalId bigint,
GranteeName nvarchar(max),
GrantorName nvarchar(max),
class_desc nvarchar(max),
permission_name nvarchar(max),
state_desc nvarchar(max),
RevokeScript nvarchar(max),
GrantScript nvarchar(max)
)
/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
--insert into #tp  SELECT * FROM OPENROWSET('SQLNCLI', ' '+@serverstring+' ', 'select * from [master].[dbo].[SrvPermissions]') AS a where GranteeName = @nm

 Select @sp = 'SELECT *
FROM OPENROWSET(''SQLNCLI'','''+@serverstring+''''+','''+'select * from ['+db_name()+'].[dbo].[SrvPermissions]'''+') as a where GranteeName = '''+@nm+''';';
	
insert into #tp exec sp_executesql @sp;

set @sp='';


		 Select @sp = 'SELECT *
FROM OPENROWSET(''SQLNCLI'','''+@serverstring+''''+','''+'select * from ['+db_name()+'].[dbo].[SrvPermissions]'''+') as a '


insert into #tp1 (GranteePrincipalId ,
GranteeName ,
GrantorName ,
class_desc ,
permission_name ,
state_desc ,
RevokeScript,
GrantScript )
exec sp_executesql @sp
	 
	 delete from #tp1 where  GranteeName <> @nm

	 insert into #tp (GranteePrincipalId ,
GranteeName ,
GrantorName ,
class_desc ,
permission_name ,
state_desc ,
RevokeScript,
GrantScript )
	select GranteePrincipalId ,
GranteeName ,
GrantorName ,
class_desc ,
permission_name ,
state_desc ,
RevokeScript,
GrantScript  from #tp1

/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
	 select @spmax = max(ID),@spmin = min (ID) from #tp
	 While @spmin <= @spmax
	 begin

	 SELECT @drop= a.RevokeScript,@create=a.GrantScript from #tp a where ID = @spmin

IF(@DiffLoginName<>'' and @countForDiffNamelogin<>0)
begin
  set @drop=replace(@drop,@nm,@DiffLoginName)
	set @create=replace(@create,@nm,@DiffLoginName)
end

Begin try

exec master..sp_executesql @drop
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [RevokePermission] =@drop where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([RevokePermission],[LoginName])select @drop,@DiffLoginName;
end try
BEGIN CATCH
SELECT @Error_Message=ERROR_MESSAGE() 
--print 'InGrantPermissionDropCatch'
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message],'Error while Revoking permission for login =['+@DiffLoginName+']' as ErrorHandlingFromDROPPermission
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [IsErrorReported]=1,[RevokePermission] = @Error_Message+ ' | Error while Revoking permission for login = ['+@DiffLoginName+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([RevokePermission],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while Revoking permission for login = ['+@DiffLoginName+']',@DiffLoginName,1;
END CATCH
set @Error_Message=''


Begin try
exec master..sp_executesql @create

IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [GrantPermission] =@create where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([GrantPermission],[LoginName])select @create,@DiffLoginName;
end try
BEGIN CATCH
SELECT @Error_Message=ERROR_MESSAGE() 
--print 'InGrantPermissionCREATECatch'
insert into #ErrorHandling(ErrorMessage,Reason)
SELECT @Error_Message AS [Error Message], 'Error while Granting permission for login =['+@DiffLoginName+']' as ErrorHandlingFromGrantPermission
IF EXISTs(Select * from HADRSyncLoginStatus where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName)
update HADRSyncLoginStatus set [IsErrorReported]=1, [GrantPermission] =@Error_Message+ ' | Error while Granting permission for login = ['+@DiffLoginName+']' where [Timestamp]=convert(date,getdate()) and [LoginName]=@DiffLoginName
else
insert into HADRSyncLoginStatus([GrantPermission],[LoginName],[IsErrorReported])select @Error_Message + ' | Error while Granting permission for login = ['+@DiffLoginName+']',@DiffLoginName,1;
END CATCH

 Set @spmin = @spmin +1
 
end	 --- Internal loop end


set @min = @min+1
set @DiffLoginName='';
 set @countForDiffNamelogin=0;
end


/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/
/****************************************************************************EMAIL CODE***********************************************************************/

if exists ( select * from #ErrorHandling)
begin
declare @emailSubject varchar(100),
@textTitle varchar(100),
@tableHTML nvarchar(max),
@textTitle1 varchar(100)

Select @emailSubject = 'HA\DR Login Sync Report From : '+@@SERVERNAME,
@textTitle = 'Hi Team, PFB the report for Login sync status. Please fix the issues reported below.'
-- @textTitle1='Deadlock occured in the server please find below the details'
--Deadlock occured in the server, please find below the deadlock details<body></html>'
set @tableHTML = '<html><head><style>' +
'td {border: solid black 1px;padding-left:5px;padding-right:5px;padding-top:1px;padding-bottom:1px;font-size:11pt;} ' +
'</style></head><body>' +
'<div style="margin-top:20px; margin-left:5px; margin-bottom:15px; font-weight:bold; font-size:1.3em; font-family:calibri;">' +
@textTitle + '</div>' +

'<div style="margin-left:10px; font-family:Calibri;"><table cellpadding=0 cellspacing=0 border=0>' +
'<tr bgcolor=#4b6c9e>' +
'<td align=center><font face="calibri" color=White><b>ErrorMessage</b></font></td>' +
'<td align=center><font face="calibri" color=White><b>Reason</b></font></td>' +
'</tr>'

    DECLARE @StartIndex1 INT, @EndIndex1 INT
	DECLARE  @Input NVARCHAR(MAX)
	DECLARE @Character CHAR(1)


declare @body varchar(max)
select @body =
( select distinct

td = [ErrorMessage], 
td = [Reason]

from #ErrorHandling order by [Reason]

for XML raw('tr'), elements
)
set @body = REPLACE(@body, '<td>', '<td align=center><font face="calibri">')
set @body = REPLACE(@body, '</td>', '</font></td>')
set @body = REPLACE(@body, '_x0020_', space(1))
set @body = Replace(@body, '_x003D_', '=')
set @body = Replace(@body, '<tr><TRRow>0</TRRow>', '<tr bgcolor=#F8F8FD>')
set @body = Replace(@body, '<tr><TRRow>1</TRRow>', '<tr bgcolor=#EEEEF4>')
set @body = Replace(@body, '<TRRow>0</TRRow>', '')
set @tableHTML = @tableHTML + @body + '</table></div></body></html>'
set @tableHTML = '<div style="color:Black; font-size:11pt; font-family:Calibri; width:100px;">' + @tableHTML + '</div>'

IF (SELECT COUNT(*) from #ErrorHandling)>0
BEGIN 

exec msdb.dbo.sp_send_dbmail
@profile_name = @MailProfile,
@recipients = @EMAILIDS,
@body = @tableHTML,
@subject = @emailSubject,
@body_format = 'HTML'

END 

END

Delete from [HADRSyncLoginStatus] where [Timestamp]<(convert(date,getdate()-30))
END
drop table #ErrorHandling
/****** Created By Rajiv Jog, https://www.linkedin.com/in/rajivjog/ ******/




GO


