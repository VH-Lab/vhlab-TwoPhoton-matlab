function [respfile, rawfile] = tpStackSavedFilenames(tpstack_file, dirname, exppath)
% TPSTACKSAVEDFILENAMES - Find the saved response and raw-data files of a stack recording
%
% [RESPFILE, RAWFILE] = TPSTACKSAVEDFILENAMES(TPSTACK_FILE, DIRNAME, [EXPPATH])
%
% Returns the full path of the file of saved responses (RESPFILE) and the file
% of raw data (RAWFILE) that analyzetpstack wrote for the test directory
% DIRNAME (such as 't00001') of the stack in the file TPSTACK_FILE.
%
% analyzetpstack has stored these files in two places over the years:
%
%   Newer: in the test directory, as
%             EXPPATH/DIRNAME/STACKNAME_DIRNAME.mat      (responses)
%             EXPPATH/DIRNAME/STACKNAME_DIRNAME_raw.mat  (raw data)
%   Older: in the directory that holds the stack file, with no extension, as
%             STACKDIR/STACKNAME_DIRNAME                 (responses)
%             STACKDIR/STACKNAME_DIRNAME_raw             (raw data)
%
% The newer location is checked first. If a file is not found in either
% location, an empty string is returned for it. Both kinds of file are
% MAT-files and should be read with LOAD(FILENAME,'-mat').
%
% EXPPATH is the experiment directory. If it is not given, it is assumed to be
% two directories above the directory that holds TPSTACK_FILE.
%
% See also: TPSTACKCELLINFO, ANALYZETPSTACK_GETSAVEDFILENAME, ANALYZETPSTACK_GETOLDSAVEDFILENAME

if nargin<3 || isempty(exppath),
	exppath = fileparts(fileparts(fileparts(tpstack_file)));
end;

[stackdir,stackname] = fileparts(tpstack_file);

respfile = '';
rawfile = '';

candidates = {fullfile(exppath,dirname,[stackname '_' dirname '.mat']), fullfile(stackdir,[stackname '_' dirname])};
for i=1:numel(candidates),
	if exist(candidates{i},'file')==2, respfile = candidates{i}; break; end;
end;

candidates = {fullfile(exppath,dirname,[stackname '_' dirname '_raw.mat']), fullfile(stackdir,[stackname '_' dirname '_raw'])};
for i=1:numel(candidates),
	if exist(candidates{i},'file')==2, rawfile = candidates{i}; break; end;
end;
